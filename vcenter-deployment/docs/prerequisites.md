# VCSA deployment prerequisites checklist

Use this before running `make deploy`.

## Network / DNS

- [ ] Management network reaches the target ESXi (or existing vCenter)
- [ ] Static IP reserved for the new VCSA
- [ ] Forward DNS `A` record: `VCSA_FQDN` → `VCSA_IP`
- [ ] Reverse DNS `PTR` record: `VCSA_IP` → `VCSA_FQDN`
- [ ] Gateway reachable from the jump host
- [ ] DNS servers listed in `DNS_SERVERS` resolve the FQDN correctly

## Target infrastructure

### ESXi target (`DEPLOY_TARGET=esxi`)

- [ ] ESXi hostname/IP and root credentials
- [ ] Datastore with enough free space for the chosen `DEPLOYMENT_OPTION`
- [ ] Port group / `DEPLOYMENT_NETWORK` exists and is reachable

### Existing vCenter target (`DEPLOY_TARGET=vc`)

- [ ] Existing vCenter credentials with deploy privileges
- [ ] Datacenter / cluster (or host) path correct
- [ ] Datastore and network visible on the chosen target

## Time

- [ ] NTP configured **or** leave `NTP_SERVERS` empty on ESXi target to use `time_tools_sync`
- [ ] Jump host clock is accurate

## Installer

- [ ] VCSA ISO mounted or extracted
- [ ] `VCSA_ISO_PATH` points at the ISO root containing `vcsa-cli-installer/`
- [ ] Jump host OS matches an available installer binary (`lin64`, `mac`, or `win32`)

## Credentials / sizing

- [ ] Strong `VCSA_ROOT_PASSWORD` and `SSO_PASSWORD` (ASCII only)
- [ ] `DEPLOYMENT_OPTION` appropriate for host/VM count
- [ ] `APPLIANCE_NAME` unique on the target host/cluster
