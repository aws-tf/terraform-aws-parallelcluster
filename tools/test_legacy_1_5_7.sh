#!/usr/bin/env bash
# Runs with Terraform 1.5.7, whose `terraform test` ignores *.tftest.hcl files, the plan
# and the apply of the tests of an example, then destroys everything. The test passes if
# plan, apply and destroy succeed.
#
# Usage, from any directory: bash tools/test_legacy_1_5_7.sh <example directory>
#
# The example settings are in <example directory>/tests/legacy_1_5_7.env, which sets:
#   VARS           the -var options set by the example tests;
#   SETUP_DIR      optional, a configuration applied first, as the setup_tests run does,
#                  relative to the example directory;
#   SETUP_OUTPUTS  the outputs of SETUP_DIR passed to the example as variables with the same name.
set -eo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <example directory>" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EXAMPLE_DIR="$(cd "$1" && pwd)"

# Resets the settings, so that none comes from the environment, then loads the example ones.
VARS=()
SETUP_DIR=""
SETUP_OUTPUTS=()
source "${EXAMPLE_DIR}/tests/legacy_1_5_7.env"

BACKEND_OVERRIDE="${EXAMPLE_DIR}/legacy_test_backend_override.tf"

# Keeps the state local and temporary, as `terraform test` does, rather than in the S3 backend.
WORK_DIR="$(mktemp -d)"
export TF_DATA_DIR="${WORK_DIR}/data" TF_IN_AUTOMATION=1
cp "${SCRIPT_DIR}/legacy_test_backend_override.tf" "${BACKEND_OVERRIDE}"

# Runs terraform on the example.
function terraform_example() {
  terraform -chdir="${EXAMPLE_DIR}" "$@"
}

# Runs terraform on SETUP_DIR, with its own data directory: a data directory belongs to one configuration.
function terraform_setup() {
  TF_DATA_DIR="${WORK_DIR}/setup-data" terraform -chdir="${EXAMPLE_DIR}/${SETUP_DIR}" "$@"
}

function cleanup() {
  local status=$?
  terraform_example destroy -auto-approve -input=false "${VARS[@]}" || status=1
  if [[ -n "${SETUP_DIR}" ]]; then
    terraform_setup destroy -auto-approve -input=false -state="${WORK_DIR}/setup.tfstate" || status=1
  fi
  rm -f "${BACKEND_OVERRIDE}"
  rm -rf "${WORK_DIR}"
  exit "${status}"
}
trap cleanup EXIT

if [[ -n "${SETUP_DIR}" ]]; then
  terraform_setup init -input=false
  terraform_setup apply -auto-approve -input=false -state="${WORK_DIR}/setup.tfstate"
  for output in "${SETUP_OUTPUTS[@]}"; do
    VARS+=(-var "${output}=$(terraform_setup output -raw -state="${WORK_DIR}/setup.tfstate" "${output}")")
  done
fi

terraform_example init -input=false -backend-config="path=${WORK_DIR}/terraform.tfstate"

terraform_example plan -input=false "${VARS[@]}"

terraform_example apply -auto-approve -input=false "${VARS[@]}"
