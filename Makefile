ENV ?= dev
TF_DIR := platform
TFVARS := envs/$(ENV).tfvars
BACKEND_KEY := envs/$(ENV)/terraform.tfstate
TF_ARGS ?=

.PHONY: check-env init plan apply fmt lint lambda-package lambda-deploy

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

# --- API Lambda ---
# Paquet : dépendances compilées pour Lambda (Linux ARM, Python 3.13) + code de l'API.
# Reconstruit seulement si le code ou les dépendances ont changé.
LAMBDA_DIR := build/lambda
LAMBDA_ZIP := build/lambda.zip
LAMBDA_SRC := app/api/main.py app/api/lambda_handler.py app/api/requirements.txt app/api/requirements-lambda.txt

lambda-package: $(LAMBDA_ZIP)

$(LAMBDA_ZIP): $(LAMBDA_SRC)
	rm -rf $(LAMBDA_DIR) $(LAMBDA_ZIP) && mkdir -p $(LAMBDA_DIR)
	python3 -m pip install --quiet --target $(LAMBDA_DIR) -r app/api/requirements-lambda.txt \
		--platform manylinux2014_aarch64 --implementation cp --python-version 3.13 --only-binary=:all:
	cp app/api/main.py app/api/lambda_handler.py $(LAMBDA_DIR)/
	cd $(LAMBDA_DIR) && zip -qr ../lambda.zip .
	@echo ">> Paquet Lambda : $(LAMBDA_ZIP) ($$(du -h $(LAMBDA_ZIP) | cut -f1))"

# Déploie une nouvelle version du code (Terraform ne gère que l'infrastructure de la Lambda)
lambda-deploy: check-env $(LAMBDA_ZIP)
	aws lambda update-function-code --function-name $(ENV)-portfolio-api \
		--zip-file fileb://$(LAMBDA_ZIP) --query 'LastModified' --output text
	aws lambda wait function-updated --function-name $(ENV)-portfolio-api
	@echo ">> Code déployé sur $(ENV)-portfolio-api"
