# Cortex Cloud Playground (GCP)

## Variables

| Variable | Default | What it does |
|---|---|---|
| `billing_account` | — | Project billing account. |
| `org_id` | — | Organization where the project is created. |
| `name_prefix` | `cortex-sbx-` | Prefix for all resources. |
| `gke_enabled` | `true` | Creates/deletes the GKE cluster and the node SA. |
| `gke_subnet` | `isolated` | GKE subnet: `public`, `private` or `isolated`. |
| `binary_authorization_enabled` | `false` | Creates/deletes the Binary Authorization KMS key, attestor and policy. |
| `gke_binauthz_enabled` | `false` | Enforces Binary Authorization on GKE (needs `binary_authorization_enabled`). |
| `isolated_internet_access` | `false` | Gives the `isolated` subnet internet via NAT. |
| `vpc_flow_logs_enabled` | `false` | Enables VPC Flow Logs (5s, 100% sampling, all metadata) on all subnets. |
| `registry_enabled` | `true` | Creates/deletes the Artifact Registry and its images. |
| `github_actions_enabled` | `false` | Creates/deletes the Workload Identity Federation pool/provider and the SA GitHub Actions uses to push to the registry (needs `registry_enabled`). |
| `github_repository` | `Redevaerk/cortex-cloud-playground` | Only GitHub repository allowed to authenticate via WIF. |
| `broker_image_enabled` | `false` | Creates/deletes the VMDK bucket, APIs and import IAM. |
| `broker_enabled` | `false` | Creates/deletes the broker VM and firewalls. |
| `broker_image` | `<name_prefix>broker` | Name of the imported image. |
| `broker_machine_type` | `e2-standard-2` | Broker machine type. |
| `broker_allowed_ips` | `[]` | IPs allowed to reach the broker console (TCP 4443). |
| `broker_agent_proxy_port` | `8888` | Agent Proxy port. |

## Deploy

```hcl
billing_account = "XXXXXX-XXXXXX-XXXXXX"
org_id          = "000000000000"
```

```shell
terraform init
terraform apply
```

## Broker VM

### 1. Bucket and IAM

```hcl
broker_image_enabled = true
```

```shell
terraform apply
```

### 2. Image upload and import

```shell
gcloud storage cp broker-vm-<version>.vmdk gs://<project_id>-broker-vms/
```

```shell
gcloud compute images import cortex-sbx-broker \
  --cmd-deprecated \
  --project=<project_id> \
  --data-disk \
  --source-file=gs://<project_id>-broker-vms/broker-vm-<version>.vmdk \
  --network=cortex-sbx-vpc \
  --subnet=cortex-sbx-private \
  --zone=europe-west1-b
```

```shell
gcloud compute images describe cortex-sbx-broker --project=<project_id>
```

### 3. VM

```hcl
broker_enabled     = true
broker_allowed_ips = ["<ip>/32"]
```

```shell
terraform apply
terraform output broker_external_ip
```

Console: `https://<broker_external_ip>:4443`

### 4. Agent Proxy

Cortex console: broker → **Add** → **Local Agent Settings** → Proxy `Enabled`, Port `8888`, Interface `All`.

```shell
terraform output broker_internal_ip
```

```shell
kubectl run net-test --rm -it --restart=Never --image=gcr.io/cloud-builders/curl -- \
  -sS -m 10 -x http://<broker_internal_ip>:8888 -o /dev/null -w "%{http_code}\n" \
  https://distributions.traps.paloaltonetworks.com
```

## Registry

```shell
gcloud auth configure-docker europe-west1-docker.pkg.dev
docker tag <image> $(terraform output -raw registry_url)/<image>
docker push $(terraform output -raw registry_url)/<image>
```

## Vulnerable container

```shell
kubectl run dvwa --image=vulnerables/web-dvwa --port=80
```

## Shut down

Deletes everything except the project, the VMDK bucket and the broker image:

```hcl
broker_image_enabled = true
broker_enabled       = false
gke_enabled          = false
registry_enabled     = false
```

```shell
terraform apply
```

Delete the broker image:

```shell
gcloud compute images delete cortex-sbx-broker --project=<project_id>
```

Delete everything:

```shell
terraform destroy
```
