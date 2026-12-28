# Application routing

Stop Part 1 first because both servers use `192.168.56.110`. Keep `p1/` beside
`p2/` for the shared Rocky Linux and K3s provisioning scripts. Run these commands from `p2/`.

```sh
vagrant up
vagrant ssh ael-mouzS
hostname
ip -br addr
kubectl get nodes -o wide
kubectl get all
kubectl get ingress apps -o yaml
exit
```

Run `make defense` in `p2/` for the live cluster, Ingress and four HTTP checks.
Use `make deploy` to upload edited manifests without reinstalling K3s.

Expect one Ready node, `ael-mouzs`, and three Deployments in `default`.
App 2 has three replicas. Apps 1 and 3 have one each. From the host, run

```sh
curl -H 'Host: app1.com' http://192.168.56.110/
curl -H 'Host: app2.com' http://192.168.56.110/
curl -H 'Host: unknown.example' http://192.168.56.110/
curl http://192.168.56.110/
```

The first two requests select apps 1 and 2. An unmatched host or direct IP
selects app 3. The message identifies the app.

## How it works

Vagrant reads the address from `confs/k3s.yaml`. The `confs/firewall.xml` firewall
zone accepts HTTP and SSH from the host-only network. Vagrant uploads the
files in `confs/apps/`.
[K3s deploys the manifests automatically](https://docs.k3s.io/installation/packaged-components)
from `/var/lib/rancher/k3s/server/manifests/`. Each app file defines a Deployment
and Service. The [Hello Kubernetes image](https://github.com/paulbouwer/hello-kubernetes)
serves a different `MESSAGE` for each app.

Traefik uses `confs/apps/ingress.yaml` to select the Service. Run
`vagrant provision --provision-with manifests,deploy,check` after changing a manifest.
On each boot, `scripts/apps.sh` waits for all four routes before checking the Deployment rollouts.

Run `make p2-halt` from the repository root for a normal guest shutdown.
Vagrant uses its default shutdown timeout. P2 uses one virtual CPU on all platforms.
