SHELL := /bin/bash
ENV_FILE ?= config/deploy.env

.PHONY: help config precheck deploy validate ansible-precheck ansible-deploy clean

help:
	@echo "vCenter deployment targets:"
	@echo "  make config            Generate VCSA JSON from $(ENV_FILE)"
	@echo "  make precheck          Run DNS/network + installer precheck"
	@echo "  make deploy            Deploy VCSA"
	@echo "  make validate          Check vCenter UI/API after deploy"
	@echo "  make ansible-precheck  Ansible precheck-only run"
	@echo "  make ansible-deploy    Ansible full deploy + validate"
	@echo "  make clean             Remove generated configs and local logs"

config:
	./scripts/generate-config.sh --env "$(ENV_FILE)"

precheck:
	./scripts/precheck.sh --env "$(ENV_FILE)"

deploy:
	./scripts/deploy.sh --env "$(ENV_FILE)"

validate:
	./scripts/validate.sh --env "$(ENV_FILE)"

ansible-precheck:
	ansible-playbook ansible/deploy-vcsa.yml -e env_file="$(ENV_FILE)" -e precheck_only=true

ansible-deploy:
	ansible-playbook ansible/deploy-vcsa.yml -e env_file="$(ENV_FILE)" -e precheck_only=false

clean:
	rm -rf config/generated logs
