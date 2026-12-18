# Run in the standalone Rocky Linux guest.
.DEFAULT_GOAL := help
PROJECT = iot-p3
ORIGIN = https://github.com/ael-mouz/ael-mouz-iot-gitops.git
REPO ?= $(HOME)/iot-gitops
include scripts/gitops.mk

.PHONY: help install up
help:
	@echo "Setup     install  up (select GitHub)"
	@echo "Defense   status  source  check  defense"
	@echo "GitHub    clone  publish-v2  publish-v1 (publish commits and pushes)"
	@echo "Private   argo-password (prints initial password)"

install:
	sudo bash scripts/install.sh

up:
	sudo bash scripts/setup.sh
