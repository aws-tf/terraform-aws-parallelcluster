#!/usr/bin/env bash
# Runs with Terraform 1.5.7, whose `terraform test` ignores *.tftest.hcl files, the tests of a
# configuration (the module, a submodule or an example): a plan for each run block, or an apply
# if the tests apply, then destroys what was applied. The test passes if every plan, apply and
# destroy succeeds.
#
# Usage, from any directory: bash tools/test_legacy_1_5_7.sh <configuration directory>
#
# The settings are in <configuration directory>/tests/legacy_1_5_7.env, which sets:
#   RUNS                one entry per run block of the tests, with the -var options of that run;
#   APPLY               optional, true to apply each run, as the apply tests do, rather than plan it;
#   PROVIDERS_OVERRIDE  optional, true to configure the providers as the tests do, with
#                       tools/legacy_test_providers.tf;
#   SETUP_DIR           optional, a configuration applied first, as the setup_tests run does,
#                       relative to the configuration directory;
#   SETUP_OUTPUTS       the outputs of SETUP_DIR passed to every run as variables with the same name;
#   TARGETS             optional, resources or modules applied alone, one at a time, before each run, when
#                       Terraform 1.5.7 cannot plan the whole configuration before they exist.
set -eo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <configuration directory>" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$(cd "$1" && pwd)"

# Resets the settings, so that none comes from the environment, then loads the configuration ones.
RUNS=()
APPLY=false
PROVIDERS_OVERRIDE=false
SETUP_DIR=""
SETUP_OUTPUTS=()
TARGETS=()
# Set by the script: the -var options from the outputs of SETUP_DIR, and those of the current run.
SETUP_VARS=()
RUN_VARS=()

source "${CONFIG_DIR}/tests/legacy_1_5_7.env"

# Keeps the state local and temporary, as `terraform test` does, rather than in the S3 backend.
WORK_DIR="$(mktemp -d)"
export TF_DATA_DIR="${WORK_DIR}/data" TF_IN_AUTOMATION=1
cp "${SCRIPT_DIR}/legacy_test_backend_override.tf" "${CONFIG_DIR}/"
if [[ "${PROVIDERS_OVERRIDE}" == true ]]; then
  cp "${SCRIPT_DIR}/legacy_test_providers.tf" "${CONFIG_DIR}/"
fi

# Runs terraform on the configuration.
function terraform_config() {
  terraform -chdir="${CONFIG_DIR}" "$@"
}

# Runs terraform on SETUP_DIR, with its own data directory: a data directory belongs to one configuration.
function terraform_setup() {
  TF_DATA_DIR="${WORK_DIR}/setup-data" terraform -chdir="${CONFIG_DIR}/${SETUP_DIR}" "$@"
}

function cleanup() {
  local status=$?
  if [[ "${APPLY}" == true ]]; then
    terraform_config destroy -auto-approve -input=false "${RUN_VARS[@]}" "${SETUP_VARS[@]}" || status=1
  fi
  if [[ -n "${SETUP_DIR}" ]]; then
    terraform_setup destroy -auto-approve -input=false -state="${WORK_DIR}/setup.tfstate" || status=1
  fi
  rm -f "${CONFIG_DIR}/legacy_test_backend_override.tf" "${CONFIG_DIR}/legacy_test_providers.tf"
  rm -rf "${WORK_DIR}"
  exit "${status}"
}
trap cleanup EXIT

if [[ -n "${SETUP_DIR}" ]]; then
  terraform_setup init -input=false
  terraform_setup apply -auto-approve -input=false -state="${WORK_DIR}/setup.tfstate"
  for output in "${SETUP_OUTPUTS[@]}"; do
    SETUP_VARS+=(-var "${output}=$(terraform_setup output -raw -state="${WORK_DIR}/setup.tfstate" "${output}")")
  done
fi

terraform_config init -input=false -backend-config="path=${WORK_DIR}/terraform.tfstate"

for run in "${RUNS[@]}"; do
  # read rather than an unquoted expansion, which would expand glob characters such as [].
  read -r -a RUN_VARS <<< "${run}"
  if [[ "${APPLY}" == true ]]; then
    # apply plans first to the specified targets, if the test requires it
    for target in "${TARGETS[@]}"; do
      terraform_config apply -auto-approve -input=false "${RUN_VARS[@]}" "${SETUP_VARS[@]}" -target="${target}"
    done
    terraform_config apply -auto-approve -input=false "${RUN_VARS[@]}" "${SETUP_VARS[@]}"
  else
    terraform_config plan -input=false "${RUN_VARS[@]}" "${SETUP_VARS[@]}"
  fi
done
