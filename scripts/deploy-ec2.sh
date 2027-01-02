#!/bin/bash
set -euo pipefail

export AWS_REGION="eu-north-1"
export COLLECTIONS_PARAMS_PREFIX="/collections-service/dev"
export KEYCLOAK_PARAMS_PREFIX="/keycloak/dev"
: "${ECR_REGISTRY:?ECR_REGISTRY is not set}"

get() {
  aws ssm get-parameter \
            --region "$AWS_REGION" \
            --name "$2/$1" \
            --with-decryption \
            --query "Parameter.Value" \
            --output text
}

COLLECTIONS_DATASOURCE_URL=$(get COLLECTIONS_DATASOURCE_URL "$COLLECTIONS_PARAMS_PREFIX")
COLLECTIONS_DATASOURCE_USERNAME=$(get COLLECTIONS_DATASOURCE_USERNAME "$COLLECTIONS_PARAMS_PREFIX")
COLLECTIONS_DATASOURCE_PASSWORD=$(get COLLECTIONS_DATASOURCE_PASSWORD "$COLLECTIONS_PARAMS_PREFIX")
KEYCLOAK_ADMIN=$(get ADMIN_NAME "$KEYCLOAK_PARAMS_PREFIX")
KEYCLOAK_ADMIN_PASSWORD=$(get ADMIN_PASSWORD "$KEYCLOAK_PARAMS_PREFIX")

export COLLECTIONS_DATASOURCE_URL COLLECTIONS_DATASOURCE_USERNAME COLLECTIONS_DATASOURCE_PASSWORD
export KEYCLOAK_ADMIN KEYCLOAK_ADMIN_PASSWORD

for repo in /opt/users /opt/collections; do
  git -C "$repo" fetch origin development
  git -C "$repo" reset --hard origin/development
done

cd /opt/infra
git pull --ff-only

aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$ECR_REGISTRY"
docker compose config --quiet
docker compose pull
docker compose up -d --force-recreate --remove-orphans
docker image prune -f