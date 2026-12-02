# Artifact Attestation (Cortex Cloud)

End-to-end test of Cortex Cloud Artifact Attestation (Supply Chain Security) in a GitHub Actions pipeline.

## GitHub secrets

Create these under **Settings > Secrets and variables > Actions** in the repository.

| Secret | Value |
|---|---|
| `CORTEX_API_BASE_URL` | Tenant API Base URL, in the form `https://api-<tenant>.xdr.<region>.paloaltonetworks.com` |
| `CORTEX_API_KEY` | Cortex API key |
| `CORTEX_API_KEY_ID` | Cortex API key ID |
| `COSIGN_PRIVATE_KEY` | Full contents of the cosign private key (`cosign.key`) |
| `COSIGN_PASSWORD` | Password of the cosign private key |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `terraform output github_workload_identity_provider` (in `infrastructure/terraform/gcp`) |
| `GCP_SERVICE_ACCOUNT` | `terraform output github_service_account` |



--------
COSIGN_PASSWORD="password123" cosign generate-key-pair --output-key-prefix attest-demo


export CORTEX_API_BASE_URL=https://api-rv.xdr.eu.paloaltonetworks.com
export CORTEX_API_KEY='0r2BdL29nUDbnFpzpI5lyhrGGyB0srNs8VYtA9i92SsXCatPKbL2tdqZPd44OSc1sgfhQuK6NMH3bRPnWdbLA5ILm07DcSpFw0OpY6j5506u0B4IEVLqCuyDykDeMveq'
export CORTEX_API_KEY_ID='8'
cortexcli attest setting register-key --public-key-name attest-demo --public-key-value @cosign.pub
cortexcli attest setting set-rotation-days --public-key-name attest-demo --days 90
cortexcli attest view-keys --public-key-name attest-demo


export CORTEX_API_BASE_URL=https://api-rv.xdr.eu.paloaltonetworks.com


1. GCP: já está feito, com o terraform apply.
2. Gerar o par de chaves numa pasta fora do repositório, por exemplo ~/cortex-keys. O comando pede uma password, e o par gerado é ECDSA P-256.
mkdir -p ~/cortex-keys && cd ~/cortex-keys
cosign generate-key-pair
3. Registar a chave pública no tenant. O nome tem de ser attest-demo, igual ao PUBLIC_KEY_NAME do workflow. O registo aplica 90 dias de rotação por omissão. O segundo comando torna esse período explícito.
export CORTEX_API_BASE_URL=https://api-rv.xdr.eu.paloaltonetworks.com
export CORTEX_API_KEY='<api key>'
export CORTEX_API_KEY_ID='<api key id>'
cortexcli attest setting register-key --public-key-name attest-demo --public-key-value @cosign.pub
cortexcli attest setting set-rotation-days --public-key-name attest-demo --days 90
cortexcli attest view-keys --public-key-name attest-demo
4. Secrets do GitHub. Os dois comandos com terraform output têm de correr dentro de infrastructure/terraform/gcp.
gh secret set CORTEX_API_KEY
gh secret set CORTEX_API_KEY_ID
gh secret set COSIGN_PASSWORD
gh secret set COSIGN_PRIVATE_KEY < ~/cortex-keys/cosign.key
gh secret set GCP_WORKLOAD_IDENTITY_PROVIDER --body "$(terraform output -raw github_workload_identity_provider)"
gh secret set GCP_SERVICE_ACCOUNT --body "$(terraform output -raw github_service_account)"
   Os comandos sem --body nem < pedem o valor de forma interativa, por isso o valor não fica no histórico da shell. O CORTEX_API_BASE_URL não é preciso como secret, porque o URL está fixo no workflow.
5. No Cortex:
   - Confirma que o repositório está integrado (integração GitHub). Sem isso, as deteções não aparecem.
   - Em Supply Chain Security > Policies, confirma que a policy de attestation está ativa.
   - Em Settings > Configuration > Supply Chain Security > Attestation, confirma que a chave attest-demo aparece.
6. Commit e push para main. O push dispara o workflow build-sign.
7. Confirmar no Artifact Registry. Para a imagem assinada, deve aparecer o digest da imagem e as entradas .sig e .att.
gcloud artifacts docker images list europe-west1-docker.pkg.dev/cortex-sbx-6ec6ca/cortex-sbx-images/attest-demo --include-tags
8. Correr os dois workflows de teste:
gh workflow run scs-image-attestation-gcp-push-unsigned.yml
gh workflow run scs-image-attestation-gcp-sign-without-scan.yml
9. Esperar pelas deteções. Os scans do Cortex correm duas vezes por dia. Depois, vê em Supply Chain Security > Issues se aparecem a APPSEC-ATTEST-5 e a APPSEC-ATTEST-2.