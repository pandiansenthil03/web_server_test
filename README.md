# web_server_test

Test / lab automation repository.

## vCenter deployment

See [`vcenter-deployment/`](./vcenter-deployment/) for an automated **VMware vCenter Server Appliance (VCSA)** CLI deployment toolkit:

- JSON templates for ESXi and existing-vCenter targets
- Env-driven config generation
- Precheck, deploy, and post-deploy validation scripts
- Optional Ansible wrapper

```bash
cd vcenter-deployment
cp config/examples/deploy.env.example config/deploy.env
# edit deploy.env, mount VCSA ISO, then:
make precheck
make deploy
```
