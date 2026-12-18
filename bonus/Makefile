# Reuse the Part 3 cluster and verification commands.
.DEFAULT_GOAL := help
PROJECT = iot-bonus
ORIGIN = http://gitlab.localhost:8090/root/ael-mouz-iot-config.git
REPO ?= $(HOME)/iot-gitlab-gitops
include ../p3/scripts/gitops.mk

.PHONY: help up forward gitlab-password seed connect gitlab
help:
	@echo "Setup     up  forward  clone  seed (push to empty project)  connect"
	@echo "Defense   status  gitlab  source  check  defense"
	@echo "GitLab    publish-v2  publish-v1 (publish commits and pushes)"
	@echo "Private   gitlab-password  argo-password (print initial passwords)"

up:
	sudo bash scripts/setup.sh

# Leave this terminal open for the UI and Git operations.
forward:
	$(K) -n gitlab port-forward service/gitlab 8090:8090

gitlab-password:
	@$(K) -n gitlab exec deployment/gitlab -- grep '^Password:' /etc/gitlab/initial_root_password

# Run once after cloning a new empty project.
seed:
	@test "$$($(GIT) remote get-url origin)" = "$(ORIGIN)"
	@test -z "$$($(GIT) status --porcelain)" && ! $(GIT) rev-parse --verify HEAD >/dev/null 2>&1
	$(GIT) switch -c main
	mkdir -p "$(REPO)/p3/confs/app"
	cp ../p3/confs/app/*.yaml "$(REPO)/p3/confs/app/"
	$(GIT) add p3/confs/app
	$(GIT) commit -m "Deploy playground v1"
	$(GIT) push -u origin main

# Switch the existing Application only after GitLab has a main branch.
connect:
	git ls-remote --exit-code "$(ORIGIN)" refs/heads/main
	$(K) apply --server-side --field-manager=iot-bootstrap -f confs/argocd/project.yaml -f confs/argocd/application.yaml
	@$(MAKE) --no-print-directory check

gitlab:
	$(K) -n gitlab get deployment,pods,service,pvc
	$(K) -n gitlab exec deployment/gitlab -- head -1 /opt/gitlab/version-manifest.txt

defense: gitlab
