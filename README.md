# Clúster de Kubernetes multizona en Azure (AKS)

Infraestructura como código con Terraform para desplegar un clúster de Kubernetes de 3 nodos en Azure, repartidos en 3 zonas de disponibilidad.

**Objetivo:** tener una base de Kubernetes reproducible y de bajo costo, con los nodos distribuidos para tolerar la caída de una zona, sobre la que desplegar aplicaciones, autoescalado y monitoreo. El control plane usa el nivel Free, sin SLA.

> **Estado:** desplegado desde GitHub Actions y funcionando. El borrado con `destroy` todavía no se ha probado.

## Herramientas

| Herramienta | Para qué se usa |
|---|---|
| <img src="docs/logos/azure.svg" alt="" width="24"> Azure | La nube donde se ejecuta todo |
| <img src="docs/logos/terraform.svg" alt="" width="24"> Terraform | Describe la infraestructura como código |
| <img src="docs/logos/actions.svg" alt="" width="24"> GitHub Actions | Ejecuta Terraform e instala Argo CD |
| <img src="docs/logos/kubernetes.svg" alt="" width="24"> Kubernetes (AKS) | Ejecuta las aplicaciones en los 3 nodos |
| <img src="docs/logos/helm.svg" alt="" width="24"> Helm | Instala Argo CD y los demás componentes |
| <img src="docs/logos/argocd.svg" alt="" width="24"> Argo CD | Mantiene el clúster igual que el repositorio `aks-gitops` |

## Los tres repositorios

| Repositorio | Qué contiene | Quién lo despliega |
|---|---|---|
| **azure-aks-multizone** (este) | El clúster, sus permisos y Argo CD | GitHub Actions |
| [aks-gitops](https://github.com/Lennartt19/aks-gitops) | Lo que se ejecuta dentro: Traefik, HTTPS, monitoreo y la aplicación Orders | Argo CD |
| [orders-app](https://github.com/Lennartt19/orders-app) | El código fuente de la aplicación Orders | Se publica como imágenes en Docker Hub |

Están separados porque cambian por motivos distintos: la infraestructura casi nunca, y las aplicaciones a menudo.

## Despliegue en 5 pasos

![Pasos para desplegar la plataforma completa](docs/deployment-steps.svg)

Los detalles de cada paso están en [Preparación inicial](#preparación-inicial) y [Despliegue](#despliegue).

## Arquitectura

![Arquitectura del clúster AKS en tres zonas de disponibilidad](docs/architecture.svg)

### Cómo crea GitHub Actions el clúster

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
| Internet | Load Balancer Standard con dos IP públicas: una de salida, creada con el clúster, y otra de entrada, creada al desplegar Traefik |
| Identidad | Administrada por Azure (`SystemAssigned`), sin contraseñas |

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

**Infraestructura - Clúster AKS con Terraform** (`terraform.yml`)

| Cuándo | Qué hace | Accede a Azure |
|---|---|---|
| Pull request o push a `main` | Revisa el formato y valida el código | No |
| Manual, `plan` | Muestra los cambios sin aplicarlos | Sí |
| Manual, `apply` | Crea o actualiza la infraestructura | Sí |
| Manual, `destroy` | Borra el clúster, tras escribir `aks-multizone` como confirmación | Sí |

**GitOps - Instalación de Argo CD** (`platform.yml`)

| Cuándo | Qué hace | Accede a Azure |
|---|---|---|
| Pull request o push a `main` | Genera los manifiestos de Argo CD para comprobar que son válidos | No |
| Manual, `preview` | Simula la instalación sin guardar cambios | Sí |
| Manual, `install` | Instala o actualiza Argo CD y lo conecta con `aks-gitops` | Sí |

Las ejecuciones manuales solo funcionan desde `main`. El acceso a Azure usa OIDC, sin contraseñas, y necesita estos secrets en el repositorio: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` y `AZURE_SUBSCRIPTION_ID`.

## Requisitos

- Terraform 1.17 o superior
- Azure CLI, con la sesión iniciada (`az login`)
- Proveedores `Microsoft.ContainerService`, `Microsoft.Compute`, `Microsoft.Network`, `Microsoft.Storage` y `Microsoft.ManagedIdentity` registrados en la suscripción
- Rol `Owner` en la suscripción para aplicar `bootstrap/`, porque asigna permisos
- `kubectl` (se instala con `sudo az aks install-cli`)

## Preparación inicial

**Paso 1.** Solo hace falta una vez. Adapta antes los nombres de `backend.tf` y `variables.tf` a tu suscripción, y crea `bootstrap/terraform.tfvars`:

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

## Despliegue

Estos pasos se repiten cada vez que se crea el clúster. Los workflows se ejecutan en GitHub, pestaña **Actions**.

### Paso 2. Crear el clúster

Workflow **Infraestructura - Clúster AKS con Terraform**: ejecuta `plan`, revisa el resumen y después ejecuta `apply`.

Al terminar, conéctate y comprueba que hay un nodo en cada zona:

```bash
az aks get-credentials --resource-group rg-aks-multizone --name aks-multizone
kubectl get nodes -L topology.kubernetes.io/zone
```

### Paso 3. Crear las contraseñas

Se generan al azar y solo existen en el clúster, porque los repositorios son públicos. Hazlo **antes** de instalar Argo CD; sin ellas, la aplicación y Grafana no arrancan.

```bash
# Base de datos de Orders
kubectl create namespace orders
kubectl create secret generic database-credentials -n orders \
  --from-literal=DB_PASSWORD="$(openssl rand -hex 16)"

# Grafana
kubectl create namespace monitoring
kubectl create secret generic grafana-admin -n monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password="$(openssl rand -hex 16)"
```

### Paso 4. Instalar Argo CD

Workflow **GitOps - Instalación de Argo CD**: ejecuta `install`.

### Paso 5. Comprobar el despliegue

Argo CD instala solo todo lo que hay en `aks-gitops`. Tarda unos minutos. Está listo cuando todas las aplicaciones aparecen como `Synced` y `Healthy`:

```bash
kubectl get applications -n argocd
```

La aplicación queda publicada en <https://aks-multizone-orders.chilecentral.cloudapp.azure.com>. Si algo falla, consulta la [guía de problemas](https://github.com/Lennartt19/aks-gitops/blob/main/docs/troubleshooting.md).

## Abrir los paneles

Argo CD y Grafana no están expuestos a Internet. Se abren con un túnel desde el equipo local, con el usuario `admin`:

| Panel | Túnel | Dirección |
|---|---|---|
| Argo CD | `kubectl port-forward service/argocd-server -n argocd 8080:443` | <https://localhost:8080> |
| Grafana | `kubectl port-forward service/monitoring-grafana -n monitoring 3000:80` | <http://localhost:3000> |

El navegador avisará de que el certificado de Argo CD no es de confianza: es normal, porque lo genera el propio Argo CD.

Para ver las contraseñas:

```bash
kubectl get secret argocd-initial-admin-secret -n argocd -o jsonpath='{.data.password}' | base64 -d; echo
kubectl get secret grafana-admin -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

## Borrar el clúster

Ejecuta el workflow de infraestructura con `destroy` y escribe `aks-multizone` para confirmar. Así se detiene el cobro del clúster.

- **Se pierde** todo lo que hay dentro: base de datos, métricas, logs, contraseñas y certificado.
- **Permanece** lo creado por `bootstrap/`, para poder desplegar de nuevo. Solo el almacenamiento del estado tiene un costo, de céntimos al mes.
- **Al recrearlo** se repiten los pasos 2 a 5. Let's Encrypt permite 5 certificados iguales cada 7 días, así que no conviene recrearlo más veces por semana.

## Costo aproximado

| Uso | USD |
|---|---|
| Por hora encendido | ~0,38 |
| 40 horas al mes | ~15 |
| 24/7 durante un mes | ~276 |

Incluye los nodos, sus discos, el Load Balancer y las dos IP públicas. Calculado con precios públicos de diciembre de 2026, sin impuestos ni tráfico. Argo CD, el monitoreo y la aplicación no añaden costo: usan los mismos nodos.

## Límites

- **Cuota:** la suscripción permite 6 vCPU por región y los 3 nodos las usan todas. No se pueden añadir más nodos.
- **Datos temporales:** la base de datos, las métricas y los logs se guardan dentro de los pods, sin discos de Azure. Se pierden si se recrea el pod.
- **Actualizaciones:** las automáticas de los nodos están desactivadas, porque necesitan un nodo temporal que no cabe en la cuota.

## Seguridad

- El estado contiene credenciales del clúster. Se guarda en un contenedor privado de Azure Blob Storage, nunca en Git.
- GitHub entra en Azure con OIDC, sin contraseñas, y solo desde la rama `main`.
- La identidad de GitHub solo tiene permisos sobre `rg-aks-multizone` y el contenedor de su estado.
- El almacenamiento del estado no admite claves ni acceso público, y conserva versiones anteriores.
- `terraform.tfvars` no se sube a Git; está en `.gitignore`.
- Las contraseñas de la base de datos y de Grafana se crean a mano en el clúster, nunca en Git.
- Solo la aplicación está publicada en Internet, con HTTPS. Argo CD y Grafana se abren con un túnel.
- La API de Kubernetes es accesible desde Internet, aunque exige credenciales.

*Los logotipos pertenecen a sus respectivos propietarios.*
