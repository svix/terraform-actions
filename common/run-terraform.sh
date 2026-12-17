#!/bin/bash

ENVIRONMENT="$1"
shift
TERRAFORM_ARGS="$*"

if [[ -z "$ENVIRONMENT" ]] || [[ -z "$TERRAFORM_ARGS" ]]; then
    echo >&2 "Usage: $0 environment tf_args_as_single_string"
    exit 1
fi

set -euo pipefail
shopt -s nullglob

# This script expects SOPS access to be preconfigured via environment variables
if [[ -e "tf_conf/sops/${ENVIRONMENT}" ]]; then
    # first, we decrypt the tfvars; this could probably use sops exec-file but it's kind of annoying
    for f in "tf_conf/sops/${ENVIRONMENT}/"*.auto.tfvars.json; do
        target="sops_$(basename "$f")"
        echo >&2 "Decrypting TF Var from ${f} to ${target}"
        sops decrypt --output "$target" "$f"
    done
fi

on_exit() {
    status="$?"

    find . -name 'sops_*.auto.tfvars.json' -maxdepth 1 -delete

    exit $status
}

trap on_exit EXIT INT TERM

PLAINTEXT_ENV_FILE="tf_conf/plaintext/${ENVIRONMENT}/env"

if [[ -e "$PLAINTEXT_ENV_FILE" ]]; then
    echo >&2 "Sourcing plaintext config from $PLAINTEXT_ENV_FILE..."
    set +a
    # shellcheck disable=SC1090
    . "$PLAINTEXT_ENV_FILE"
    set -a
fi

CRYPTEXT_ENV_FILE="tf_conf/sops/${ENVIRONMENT}/env.yaml"

if [[ -e "$CRYPTEXT_ENV_FILE" ]]; then
    # next, we use `sops exec-env` to load in any environment variables (typically terraform provider config)
    exec sops exec-env "tf_conf/sops/${ENVIRONMENT}/env.yaml" "terraform ${TERRAFORM_ARGS}"
else
    # shellcheck disable=SC2086
    exec terraform ${TERRAFORM_ARGS}
fi
