# Copied by test_legacy_1_5_7.sh into the example under test, to keep its state local, as
# `terraform test` does, rather than in its S3 backend. The state path is set at init.
terraform {
  backend "local" {}
}
