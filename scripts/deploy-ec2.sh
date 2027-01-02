#!/bin/bash
set -Eeuo pipefail
exec 2>&1   # keep errors in order with normal output

log() { echo; echo "=== [$(date '+%H:%M:%S')] $* ==="; }

on_error() {
  local code=$? line=$1 cmd=$2
  trap - ERR
  log "FAILED (exit $code) at line $line: $cmd"
  docker compose --project-directory /opt/infra ps -a || true
  docker compose --project-directory /opt/infra logs --tail=30 || true
  exit "$code"
}
trap 'on_error $LINENO "$BASH_COMMAND"' ERR

export AWS_REGION="eu-north-1"
COLLECTIONS_PARAMS_PREFIX="/collections-service/dev"
KEYCLOAK_PARAMS_PREFIX="/keycloak/dev"
: "${ECR_REGISTRY:?ECR_REGISTRY is not set}"

# load VARIABLE_NAME PARAMETER_PATH
load() {
  echo "Loading $1 from $2"
  local value
  value=$(aws ssm get-parameter --region "$AWS_REGION" --name "$2" \
    --with-decryption --query "Parameter.Value" --output text)
  export "$1=$value"
}

log "Loading parameters"
for name in COLLECTIONS_DATASOURCE_URL COLLECTIONS_DATASOURCE_USERNAME COLLECTIONS_DATASOURCE_PASSWORD; do
  load "$name" "$COLLECTIONS_PARAMS_PREFIX/$name"
done
load KEYCLOAK_ADMIN "$KEYCLOAK_PARAMS_PREFIX/ADMIN_NAME"
load KEYCLOAK_ADMIN_PASSWORD "$KEYCLOAK_PARAMS_PREFIX/ADMIN_PASSWORD"

for repo in /opt/users /opt/collections; do
  log "Updating $repo"
  git -C "$repo" fetch origin development
  git -C "$repo" reset --hard origin/development
  git -C "$repo" log -1 --format='Now at %h by %an: %s'
done

cd /opt/infra
log "Infra is at $(git log -1 --format='%h: %s')"

log "Logging in to ECR"
aws ecr get-login-password --region "$AWS_REGION" |
  docker login --username AWS --password-stdin "$ECR_REGISTRY"

log "Validating Compose config"
docker compose config --quiet
docker compose config --images

log "Pulling images"
docker compose --progress plain pull --quiet

log "Starting containers"
docker compose --progress plain up -d --remove-orphans --wait --wait-timeout 180

log "Container status"
docker compose ps

log "Removing unused images"
docker image prune -f
log "Deploy finished"