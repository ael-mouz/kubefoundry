# Single K3s server and host-based routing
SERVER = vagrant ssh ael-mouzS
CURL ?= curl
HTTP = $(CURL) --noproxy "*" -fsS --max-time 10
URL = http://192.168.56.110/
MATCH = grep -F "Hello from $(1)."
ifeq ($(OS),Windows_NT)
ifneq ($(wildcard C:/Windows/Sysnative/curl.exe),)
CURL = C:\Windows\Sysnative\curl.exe
endif
MATCH = findstr /L /C:"Hello from $(1)."
endif
.PHONY: help validate up status halt reload ssh deploy apps ingress routes check defense

help:
	@echo "VM        validate  up  status  halt  reload  ssh"
	@echo "Update    deploy - upload app manifests and check rollouts"
	@echo "Defense   apps  ingress  routes  check  defense"

# Vagrant lifecycle and manifest updates
validate up status halt reload:
	vagrant $@

ssh:
	$(SERVER)

deploy:
	vagrant provision --provision-with manifests,deploy,check

# Inspect the live cluster without reapplying manifests.
apps:
	$(SERVER) -c "kubectl get nodes -o wide && kubectl get all"

ingress:
	$(SERVER) -c "kubectl get ingress apps -o yaml"

# Each request must return the expected application.
routes:
	$(HTTP) -H "Host: app1.com" $(URL) | $(call MATCH,app1)
	$(HTTP) -H "Host: app2.com" $(URL) | $(call MATCH,app2)
	$(HTTP) -H "Host: unknown.example" $(URL) | $(call MATCH,app3)
	$(HTTP) $(URL) | $(call MATCH,app3)

check:
	$(SERVER) -c "kubectl rollout status deployment --timeout=180s && kubectl wait --for=jsonpath={.status.readyReplicas}=3 deployment/app2 --timeout=30s"
	@$(MAKE) --no-print-directory routes

defense: status
	$(SERVER) -c "hostname && ip -br -4 addr && systemctl is-active k3s"
	@$(MAKE) --no-print-directory apps ingress check
