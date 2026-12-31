# Clúster de Kubernetes multizona en Azure (AKS)

Infraestructura como código con Terraform para desplegar un clúster de Kubernetes de 3 nodos en Azure, repartidos en 3 zonas de disponibilidad.

**Objetivo:** tener una base de Kubernetes reproducible y de bajo costo, con los nodos distribuidos para tolerar la caída de una zona, sobre la que desplegar aplicaciones, autoescalado y monitoreo. El control plane usa el nivel Free, sin SLA.

> **Estado:** desplegado y probado desde GitHub Actions. El clúster se crea y se borra según se necesite.

## Arquitectura

![Arquitectura del clúster AKS en tres zonas de disponibilidad](docs/architecture.svg)

### Flujo completo: GitHub, identidad, estado y clúster

![Flujo de despliegue desde GitHub Actions hasta Azure](docs/deployment-flow.svg)

## Qué se crea

El proyecto tiene dos partes:

- **`bootstrap/`** se aplica una sola vez, desde el equipo local. Crea el grupo del clúster, `rg-aks-multizone`, y un grupo aparte, `rg-aks-multizone-shared`, con la identidad de GitHub y el almacenamiento del estado.
- **`terraform/`** se aplica desde GitHub Actions. Crea el clúster `aks-multizone`, y AKS crea sus nodos y su red en otro grupo de recursos.

| Componente | Configuración |
|---|---|
| Región | `chilecentral` |
| Kubernetes | 1.36 |
| Control plane | Administrado por Azure, nivel Free (sin SLA) |
| Nodos | 3 × `Standard_B2as_v2` (2 vCPU y 8 GB cada uno) |
| Capacidad total | 6 vCPU y 24 GB de RAM |
| Zonas de disponibilidad | 1, 2 y 3 |
| Disco por nodo | 32 GB |
| Red | Azure CNI en modo overlay |
| Salida a Internet | Load Balancer Standard con una IP pública |
| Identidad | Administrada por Azure (`SystemAssigned`), sin contraseñas |

Lo que se ejecuta dentro del clúster (Traefik y, más adelante, aplicaciones y monitoreo) está en [aks-gitops](https://github.com/Lennartt19/aks-gitops), y lo despliega Argo CD.

## Estructura

| Ruta | Para qué sirve |
|---|---|
| `.github/workflows/terraform.yml` | Pipeline del clúster |
| `.github/workflows/platform.yml` | Pipeline que instala Argo CD |
| `.github/dependabot.yml` | Avisos de versiones nuevas |
| `bootstrap/` | Preparación inicial: identidad, permisos y almacenamiento del estado |
| `terraform/` | Clúster de Kubernetes |
| `kubernetes/argocd/` | Configuración de Argo CD y su conexión con `aks-gitops` |
| `docs/` | Diagramas |

Las dos carpetas de Terraform usan los mismos nombres de archivo: `main.tf` (recursos), `variables.tf` (valores configurables), `outputs.tf` (resultados), `providers.tf` (conexión con Azure), `backend.tf` (dónde se guarda el estado) y `terraform.tf` (versiones).

## CI/CD con GitHub Actions

| Cuándo | Qué hace | Accede a Azure |
|---|---|---|
| Pull request o push a `main` | Revisa el formato y valida el código | No |
| Manual, `plan` | Muestra los cambios sin aplicarlos | Sí |
| Manual, `apply` | Crea o actualiza la infraestructura | Sí |
| Manual, `destroy` | Borra el clúster, tras escribir `aks-multizone` como confirmación | Sí |

Las ejecuciones manuales solo funcionan desde `main`. El acceso a Azure usa OIDC, sin contraseñas, y necesita estos secrets en el repositorio: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` y `AZURE_SUBSCRIPTION_ID`.

## Requisitos

- Terraform 1.17 o superior
- Azure CLI, con la sesión iniciada (`az login`)
- Proveedores `Microsoft.ContainerService`, `Microsoft.Compute`, `Microsoft.Network`, `Microsoft.Storage` y `Microsoft.ManagedIdentity` registrados en la suscripción
- Rol `Owner` en la suscripción para aplicar `bootstrap/`, porque asigna permisos
- `kubectl` (se instala con `sudo az aks install-cli`)

## Preparación inicial

Solo hace falta una vez. Adapta antes los nombres de `backend.tf` y `variables.tf` a tu suscripción, y crea `bootstrap/terraform.tfvars`:

```hcl
subscription_id       = "<ID de tu suscripción>"
github_subject_prefix = "<prefijo del repositorio>"
```

El prefijo se obtiene con `gh api repos/<cuenta>/<repositorio>/actions/oidc/customization/sub --jq .sub_claim_prefix`.

El almacenamiento del estado aún no existe, así que la primera vez el estado se guarda en local y después se traslada a Azure:

```bash
cd bootstrap
mv backend.tf backend.tf.disabled    # 1. Empieza con el estado en local
terraform init
terraform apply
mv backend.tf.disabled backend.tf    # 2. Traslada el estado a Azure
terraform init -migrate-state
```

Si el último comando da un error 403, espera unos minutos: el permiso tarda en activarse.

Después, guarda en los secrets de GitHub el ID de la suscripción y los dos valores que muestra Terraform.

## Uso

En GitHub, pestaña **Actions**, en este orden:

1. **Infraestructura - Clúster AKS con Terraform**: ejecuta `plan`, revisa el resumen y luego ejecuta `apply` para crear el clúster.
2. **GitOps - Instalación de Argo CD**: ejecuta `install` para instalar Argo CD, que despliega el contenido de `aks-gitops`.

Para abrir el panel de Argo CD en `https://localhost:8080` (usuario `admin`):

```bash
kubectl get secret argocd-initial-admin-secret -n argocd -o jsonpath='{.data.password}' | base64 -d
kubectl port-forward service/argocd-server -n argocd 8080:443
```

Para conectarte y ver cada nodo con su zona:

```bash
az aks get-credentials --resource-group rg-aks-multizone --name aks-multizone
kubectl get nodes -L topology.kubernetes.io/zone
```

Para borrar el clúster y detener su cobro, ejecuta el workflow con `destroy`. Lo creado por `bootstrap/` permanece, para poder desplegar de nuevo; solo el almacenamiento del estado tiene un costo, de céntimos al mes.

## Costo aproximado

| Uso | USD |
|---|---|
| Por hora encendido | ~0,37 |
| 40 horas al mes | ~15 |
| 24/7 durante un mes | ~272 |

Calculado con precios públicos de diciembre de 2026, sin impuestos ni tráfico.

## Límites

- **Cuota:** la suscripción permite 6 vCPU por región y los 3 nodos las usan todas. No se pueden añadir más nodos.
- **Actualizaciones:** las automáticas de los nodos están desactivadas, porque necesitan un nodo temporal que no cabe en la cuota.

## Seguridad

- El estado contiene credenciales del clúster. Se guarda en un contenedor privado de Azure Blob Storage, nunca en Git.
- GitHub entra en Azure con OIDC, sin contraseñas, y solo desde la rama `main`.
- La identidad de GitHub solo tiene permisos sobre `rg-aks-multizone` y el contenedor de su estado.
- El almacenamiento del estado no admite claves ni acceso público, y conserva versiones anteriores.
- `terraform.tfvars` no se sube a Git; está en `.gitignore`.
- La API de Kubernetes es accesible desde Internet, aunque exige credenciales.
