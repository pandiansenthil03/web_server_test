# vCenter Deployment Setup

Automated deployment toolkit for **VMware vCenter Server Appliance (VCSA)** using the official CLI installer (`vcsa-deploy`) and JSON templates.

This does **not** bundle the VCSA ISO. Mount or extract a Broadcom/VMware VCSA ISO on a jump host that can reach the target ESXi (or existing vCenter), then run the scripts here.

## What you get

| Path | Purpose |
|------|---------|
| `templates/` | JSON templates for embedded VCSA on ESXi or existing vCenter |
| `config/examples/deploy.env.example` | Environment variable template (secrets stay out of git) |
| `scripts/generate-config.sh` | Render a ready-to-use `vcsa-deploy` JSON file |
| `scripts/precheck.sh` | DNS, connectivity, and installer precheck |
| `scripts/deploy.sh` | Full Stage-1 + Stage-2 CLI deployment |
| `scripts/validate.sh` | Post-deploy HTTPS UI/API readiness check |
| `ansible/deploy-vcsa.yml` | Optional Ansible wrapper |
| `Makefile` | Convenience targets |

## Prerequisites

1. A machine on the management network (Linux recommended; macOS/Windows also supported by the ISO installer).
2. VCSA ISO mounted/extracted; path must contain `vcsa-cli-installer/`.
3. Target ESXi host **or** an existing vCenter that can host the new appliance.
4. Reserved IP + **forward and reverse DNS** for the new VCSA FQDN.
5. Datastore, port group / network, NTP (or host tools time sync), and credentials.

DNS and time sync issues are the most common deployment failures—verify both before deploying.

## Quick start

```bash
cd vcenter-deployment

# 1. Create your env file (do not commit it)
cp config/examples/deploy.env.example config/deploy.env
# edit config/deploy.env with real values

# 2. Point VCSA_ISO_PATH at the mounted/extracted ISO
#    e.g. VCSA_ISO_PATH=/mnt/vcsa

# 3. Generate JSON + run precheck
make config
make precheck

# 4. Deploy
make deploy

# 5. Validate endpoints
make validate
```

Equivalent script form:

```bash
./scripts/generate-config.sh
./scripts/precheck.sh
./scripts/deploy.sh
./scripts/validate.sh
```

## Deploy targets

Set `DEPLOY_TARGET` in `config/deploy.env`:

- `esxi` — deploy directly onto an ESXi host (`embedded_vcsa_on_esxi`)
- `vc` — deploy onto a host/cluster managed by an existing vCenter (`embedded_vcsa_on_vc`)

Sizing is controlled by `DEPLOYMENT_OPTION` (`tiny`, `small`, `medium`, `large`, `xlarge`). Use the installer help for the exact supported list for your ISO:

```bash
/path/to/vcsa-cli-installer/lin64/vcsa-deploy --supported-deployment-sizes
```

## Ansible

```bash
ansible-playbook ansible/deploy-vcsa.yml \
  -e env_file=config/deploy.env \
  -e precheck_only=true

ansible-playbook ansible/deploy-vcsa.yml \
  -e env_file=config/deploy.env \
  -e precheck_only=false
```

Or:

```bash
make ansible-precheck
make ansible-deploy
```

## Security notes

- Keep `config/deploy.env` and `config/generated/*.json` private (passwords are embedded in the JSON for `vcsa-deploy`).
- Generated JSON files are written with mode `600`.
- Prefer a dedicated jump host; do not commit real credentials.
- Lab defaults enable `--no-ssl-certificate-verification`; disable that for production when certificates are valid.

## Manual installer equivalent

After generation, the deploy script roughly runs:

```bash
vcsa-deploy install \
  --accept-eula \
  --acknowledge-ceip \          # only if CEIP_ENABLED=true
  --no-ssl-certificate-verification \
  --verbose \
  --log-dir=./logs \
  config/generated/embedded_vcsa_on_esxi.json
```

## Troubleshooting

| Symptom | Likely cause |
|---------|--------------|
| Precheck DNS failures | Missing/incorrect A or PTR records |
| Stage 1 network errors | Wrong port group, IP conflict, gateway unreachable |
| Stage 2 SSO failures | Clock skew / NTP not working |
| Installer not found | `VCSA_ISO_PATH` does not contain `vcsa-cli-installer/` |
| SSL errors to ESXi/VC | Set `NO_SSL_CERTIFICATE_VERIFICATION=true` for lab certs |

Installer logs are written to `LOG_DIR` (default `./logs`).

## Smoke test (no ISO required)

Generate JSON from the example env to verify templating:

```bash
./scripts/test-generate.sh
```
