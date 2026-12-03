# Configures the aws-parallelcluster provider for the Terraform 1.5.7 tests of the module and
# of the submodules using it, as the provider blocks of their *.tftest.hcl files do: being
# reusable modules, they do not configure it themselves.
# test_legacy_1_5_7.sh copies this file into those configurations, whose tests/legacy_1_5_7.env
# sets PROVIDERS_OVERRIDE=true, for the duration of the test.
# The aws provider needs no configuration: it takes the region from AWS_REGION.
provider "aws-parallelcluster" {
  endpoint = "null"
  region   = "us-east-1"
}
