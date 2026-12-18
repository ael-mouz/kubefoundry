# Shared by the GitHub and GitLab labs inside the Linux VM.
K = sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl
APP = $(K) -n argocd get application playground
GIT = git -C "$(REPO)"
MANIFEST = p3/confs/app/deployment.yaml
VERIFY = sudo bash ../p3/scripts/verify.sh
.PHONY: status source check defense argo-password clone publish-v1 publish-v2

# Read-only defense commands. Verify the remote commit, not the local clone.
status:
	$(K) get nodes,namespaces
	$(K) -n argocd get pods,services
	$(K) -n dev get deployment,pods,service

source:
	@$(APP) -o wide
	@$(APP) -o jsonpath='{.spec.source}{"\n"}{.spec.destination}{"\n"}{.spec.syncPolicy}{"\n"}'
	@$(K) -n dev get deployment playground -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'

check:
	@test "$$($(APP) -o jsonpath='{.spec.project}')" = "$(PROJECT)" || { echo "Expected Argo project $(PROJECT). Run make source."; exit 1; }
	@revision=$$(git ls-remote --exit-code "$(ORIGIN)" refs/heads/main) && $(VERIFY) current "$${revision%%[[:space:]]*}"
	curl -fsS http://127.0.0.1:8888/
	@echo

defense: status source check

# Use privately, never during a projected defense.
argo-password:
	@$(K) -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
	@echo

# Write only to the dedicated GitOps clone, never to the submitted project.
clone:
	git clone "$(ORIGIN)" "$(REPO)"
	$(GIT) config user.name ael-mouz
	$(GIT) config user.email ael-mouz@users.noreply.github.com

# Publishing is explicit. Require a clean main branch at the remote tip.
publish-v1 publish-v2: check
	@test "$$($(GIT) remote get-url origin)" = "$(ORIGIN)"
	@test "$$($(GIT) branch --show-current)" = main && test -z "$$($(GIT) status --porcelain)"
	$(GIT) fetch origin main
	@test "$$($(GIT) rev-parse HEAD)" = "$$($(GIT) rev-parse FETCH_HEAD)"
	sed -i 's#image: wil42/playground:v[12]#image: wil42/playground:$(@:publish-%=%)#' "$(REPO)/$(MANIFEST)"
	$(GIT) commit -m "Deploy playground $(@:publish-%=%)" -- $(MANIFEST)
	$(GIT) push origin main
	$(VERIFY) $(@:publish-%=%) "$$($(GIT) rev-parse HEAD)"
	curl -fsS http://127.0.0.1:8888/
	@echo
