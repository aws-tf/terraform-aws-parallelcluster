# DEVELOPMENT

## Requirements
* go 1.21.5+: https://go.dev/
* terraform 1.5.7+: https://developer.hashicorp.com/terraform/install?product_intent=terraform
* pre-commit 3.6.0+: https://pre-commit.com/
* git-secrets 1.3.0+: https://github.com/awslabs/git-secrets


## Setup
```
pre-commit install
git secrets --install
git secrets --register-aws
```
## Documentation
 Documentation is generated with terraform-docs. The config file is stored at
 `.config/.terraform-docs.yml`. See: https://github.com/terraform-docs/terraform-docs.
 Run `terraform-docs markdown ./` from the root of the repository to regenerate the README
 files.

## Running an example
Change to a example folder: `cd examples/slurm.required/`
Initialize terraform: `terraform init`
Run a plan: `terraform plan -out tfplan`
Apply the plan: `terraform apply tfplan`

### Terraform State Management
Terraform state may contain some sensitive data about your resources.
By default, Terraform stores state files locally, which is an insecure practice.
In order to secure state files, all the examples are configured to use [S3 as Terraform Backend](https://developer.hashicorp.com/terraform/language/settings/backends/s3),
so that state files are not stored locally, but on S3.

When running `terraform init`, you will be prompted to specify an existing S3 bucket in `us-east-1` to store state files.
To customize the S3 destination without being prompted, you can define a backend file `terraform.tfbackend`
with the following content:

```
bucket = "my-bucket"
key    = "path/to/example/example_name/terraform.tfstate"
region = "my-region"
```

and run `terraform init -backend-config=terraform.tfbackend`.

Alternatively, you can pass settings one by one to `terraform init` as follows:

```
terraform init \
-backend-config="bucket=my-bucket" \
-backend-config="key=path/to/example/example_name/terraform.tfstate"
-backend-config="region=my-region"
```

## Testing
Tests require a connection to an AWS account so they cannot be considered unit tests. No resources are currently created. To run tests initialize terraform and run the test command. Tests exist in the main module and each submodule.

Example running tests for the main module. From the root of the repository run:

```bash
terraform init
terraform test
```

Example runnings tests for the required infra submodule:

```bash
cd ./modules/required_infra
terraform init
terraform test
```

### Testing with Terraform 1.5.7
Terraform 1.5.7 is the oldest supported version, as the last open-source release, but its
experimental `terraform test` ignores the `*.tftest.hcl` files and passes without running them.
With Terraform 1.5.7, run instead `tools/test_legacy_1_5_7.sh` on the module, a submodule or an example:
it runs a plan for each `run` block of its tests, with the same variables, and for the examples also an
apply, then destroys what was applied. The test passes if every plan, apply and destroy succeeds.
The settings of each configuration are in `<configuration>/tests/legacy_1_5_7.env`: keep them in step
with its `*.tftest.hcl` files.

From the root of the repository run:

```bash
export TFENV_TERRAFORM_VERSION=1.5.7  # if you use tfenv
export AWS_PROFILE=<your-test-profile> AWS_REGION=us-east-1
export E2E_NAME_SUFFIX="-local$(date +%s)"
export TF_VAR_name_suffix="$E2E_NAME_SUFFIX"  # a separate export: in the same one, $E2E_NAME_SUFFIX would still be empty
terraform version  # must print Terraform v1.5.7

bash tools/test_legacy_1_5_7.sh examples/api
```

To test everything:

```bash
for config in . modules/clusters modules/required_infra modules/pcluster_api examples/api examples/clusters examples/full examples/infra; do
  bash tools/test_legacy_1_5_7.sh "${config}" || echo "FAILED: ${config}"
done
bash tools/cleanup-e2e-leftovers.sh "$E2E_NAME_SUFFIX"  # removes the leftovers of a failed destroy
```

Notes:
* The tests of the examples deploy real resources in the AWS account, then destroy them.
  The other tests only plan, which requires access to the AWS account too.
* `TF_VAR_name_suffix` makes the names of the created resources unique, so that they do not clash
  with other runs, and lets `tools/cleanup-e2e-leftovers.sh` find the leftovers.
* The state is local and temporary: no backend bucket is needed.
* The `clusters` example requires an existing ParallelCluster API stack named `ParallelClusterAPI`, as its tests do.
* To test a provider built from source, first run `bash tools/use-local-provider.sh` (do not commit
  the changes it makes) and `export TF_VAR_use_unreleased_features=true`.

## Checks

Fix terraform code by using the terraform fmt command.

From the root of the project run: `terraform fmt -recursive ./`

To check without fixing use: `terraform fmt -recursive -check ./`

## Examples
Three examples exist inside the `./examples` folder. By default these examples will deploy resources using the default profile in us-east-1. If customization is needed variables can be changed using a tfvars file.
For sake of simplicity, the provided examples do not have a state locking mechanism; hence they do not support concurrent deployments insisting on the same state files.

To customize first create a `terraform.tfvars` similar to the following in one of the example folders:

```hcl
profile  = "some_profile"
role = "some_role"
region = "us-west-2"
```

The profile, role, and region correspond to the variables defined in the example. Depending on the example different variables can be set. The variable definitions can be found in the variables.tf file. It is also possible to use standard AWS cli environment variables to set these. For example, `AWS_PROFILE`, `AWS_ROLE`, `AWS_REGION` may be set in the environment.

Then run an init, plan, and apply to try out an example:

```bash
terraform init
terraform plan -out tfplan
terraform apply tfplan
```

## Tools

To clean up your local Terraform environment by removing the directories and files
created by Terraform as part of the init, plan, apply phases, run:

```
bash tools/clean.sh
```
