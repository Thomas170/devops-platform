ENV ?= dev
TF_DIR := platform
TFVARS := envs/$(ENV).tfvars
BACKEND_KEY := envs/$(ENV)/terraform.tfstate
TF_ARGS ?=

.PHONY: check-env init plan apply fmt lint

check-env:
	@test -f $(TF_DIR)/$(TFVARS) || (echo "Environnement inconnu : $(ENV)" && exit 1)
	@echo ">> Environnement : $(ENV)"

init: check-env
	terraform -chdir=$(TF_DIR) init -reconfigure -backend-config=backend.hcl -backend-config="key=$(BACKEND_KEY)"

plan: init
	terraform -chdir=$(TF_DIR) plan -var-file=$(TFVARS) $(TF_ARGS)

apply: init
	terraform -chdir=$(TF_DIR) apply -var-file=$(TFVARS) $(TF_ARGS)

fmt:
	terraform fmt -recursive

lint:
	tflint --recursive