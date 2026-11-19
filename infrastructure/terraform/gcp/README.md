# Broker na GCP

Deploy do Cortex Cloud Broker VM no projeto GCP, segundo a
[documentação oficial](https://cortex-docs.paloaltonetworks.com/cortex-cloud-runtime-security/data-management/broker-vm/set-up-and-configure-broker-vm/broker-vm-image-installations/set-up-broker-vm-on-google-cloud-platform-gcp).
Tudo o que diz respeito ao broker está em `broker.tf`.

O Terraform gere os pré-requisitos (APIs, IAM, bucket), a VM e a firewall.
O upload do VMDK e o import da imagem são feitos à mão, uma única vez: o ficheiro tem cerca de 10 GB,
o import demora entre 10 minutos e 2 horas e usa uma ferramenta `gcloud` descontinuada.

## Pré-requisitos

- Imagem VMDK do Broker VM, descarregada da consola Cortex
  (Settings → Configurations → Data Broker → Broker VMs → Add Broker).
- `gcloud` instalado e autenticado, com o projeto do Terraform:
  `gcloud config set project <project_id>`.
- **Quota `SSD_TOTAL_GB` em `europe-west1` de pelo menos 600 GB.** O VMDK tem 9,3 GB em ficheiro, mas o disco
  virtual tem 480 GiB (`qemu-img info`). O import cria um disco SSD desse tamanho, mais o disco da VM worker,
  e a quota por defeito é de 250 GB. Pedir o aumento em IAM & Admin → Quotas & System Limits →
  `Persistent Disk SSD (GB)`, região `europe-west1`. Só é preciso para o import; a VM usa `pd-standard`.

## Variáveis

| Variável | Default | Descrição |
|---|---|---|
| `broker_image_enabled` | `false` | Cria (`true`) ou apaga (`false`) os pré-requisitos do import: APIs, IAM do Cloud Build e bucket do VMDK. |
| `broker_enabled` | `false` | Cria (`true`) ou apaga (`false`) a VM e a firewall. Requer a imagem já importada. |
| `broker_image` | `<name_prefix>broker` | Nome da imagem importada à mão. |
| `broker_machine_type` | `e2-standard-2` | `e2-standard-2` para Agent Proxy; `e2-standard-4` para vários applets. |
| `broker_allowed_ips` | `[]` | CIDRs com acesso à consola web (TCP 4443). Usar `/32` para um IP. |
| `broker_agent_proxy_port` | `8888` | Porta do Agent Proxy (applet Local Agent Settings). Tem de ser igual à porta configurada no applet. |

## Deploy

1. **Pré-requisitos do import.** Cria as APIs (Storage, Cloud Build), o IAM da Compute default SA
   (`compute.admin`, `iam.serviceAccountUser`, `storage.admin`) e o bucket `<project_id>-broker-vms`.

   ```hcl
   # terraform.tfvars
   broker_image_enabled = true
   ```

   ```shell
   terraform apply
   ```

2. **Upload do VMDK e import da imagem**, feitos à mão. O projeto e o bucket saem de
   `terraform output project_id` e `terraform output broker_bucket_name`.

   ```shell
   gcloud storage cp broker-vm-<versão>.vmdk gs://<project_id>-broker-vms/

   gcloud compute images import <name_prefix>broker \
     --cmd-deprecated \
     --project=<project_id> \
     --data-disk \
     --source-file=gs://<project_id>-broker-vms/broker-vm-<versão>.vmdk \
     --network=<name_prefix>vpc \
     --subnet=<name_prefix>private \
     --zone=europe-west1-b
   ```

   A flag `--cmd-deprecated` é obrigatória nas versões atuais do `gcloud`.

   Para confirmar que a imagem ficou criada:

   ```shell
   gcloud compute images describe <name_prefix>broker --project=<project_id>
   ```

3. **VM e firewall.**

   ```hcl
   broker_enabled     = true
   broker_allowed_ips = ["<ip>/32"]
   ```

   ```shell
   terraform apply
   ```

   A consola web fica em `https://<broker_external_ip>:4443` (`terraform output broker_external_ip`).
   É lá que se faz o registo do broker no tenant Cortex.

## Agent Proxy

O GKE está na subnet `isolated`, sem acesso à internet. Os agentes chegam ao tenant Cortex através do
Agent Proxy do broker:

1. Na consola Cortex, no broker: **+ Add** → **Local Agent Settings** → Proxy `Enabled`, Port `8888`
   (igual a `broker_agent_proxy_port`), Listening Interface `All`, Caching desligado.
2. Nos agentes, configurar o proxy `<broker_internal_ip>:8888` (`terraform output broker_internal_ip`).

O Terraform cria o IP interno estático do broker (host `.2` da subnet `public`) e a firewall
`<name_prefix>broker-agent-proxy`, que abre a porta do proxy para os nodes e os pods da subnet do GKE.

Teste a partir do cluster:

```shell
kubectl run net-test --rm -it --restart=Never --image=gcr.io/cloud-builders/curl -- \
  -sS -m 10 -x http://<broker_internal_ip>:8888 -o /dev/null -w "%{http_code}\n" \
  https://distributions.traps.paloaltonetworks.com
```

## Desligar e voltar a ligar

- `broker_enabled = false` apaga a VM, as firewalls e o IP interno. A imagem fica; voltar a `true` recria a VM sem novo import.
  A VM nova arranca limpa: é preciso refazer o login inicial, o registo com um token novo e os applets.
- `broker_image_enabled = false` apaga o bucket (com o VMDK) e o IAM, e desativa a API do Cloud Build.
  A imagem não é apagada; para isso: `gcloud compute images delete <name_prefix>broker --project=<project_id>`.
- `terraform destroy` apaga o projeto inteiro, e com ele a imagem.

## Notas

- Se a imagem for reimportada com o mesmo nome, o Terraform deteta o novo ID e recria a VM no próximo apply.
- O import cria um bucket temporário `<project_id>-daisy-bkt-europe-west1`, que não é gerido pelo Terraform.
  Pode ser apagado depois do import.
- O IAM vai para a Compute default SA, que é a SA usada pelo Cloud Build em projetos novos
  (`gcloud builds get-default-service-account`). O role `storage.admin` não vem na doc, mas é necessário
  porque esta SA não tem acesso ao Storage por defeito.
- O disco do broker tem 512 GB `pd-standard` e é cobrado por inteiro, porque no GCE não há thin provisioning.
  Desligar o broker quando não estiver a ser usado.
- A firewall da porta 4443 aplica-se a todas as instâncias da VPC (como na doc), mas só aceita os IPs de `broker_allowed_ips`.
