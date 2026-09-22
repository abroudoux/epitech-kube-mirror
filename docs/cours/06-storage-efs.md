# 06 — Stockage persistant sur EFS ⚠ imposé

## Pourquoi ce chapitre

Le sujet impose que la base de données de l'application persiste ses données à travers les redémarrages de pod, en s'appuyant sur le système EFS partagé fourni au groupe. C'est un jalon dédié du cadrage (J7) avec un critère précis : "les données survivent à la suppression et à la recréation du pod de base de données" (survivre à la suppression complète du cluster n'est **pas** requis).

## Concepts de stockage Kubernetes

| Objet | Rôle |
| --- | --- |
| `StorageClass` | Décrit *comment* provisionner un volume (quel driver, quels paramètres) |
| `PersistentVolume` (PV) | Le volume réel, provisionné (statiquement ou dynamiquement) |
| `PersistentVolumeClaim` (PVC) | La *demande* de stockage faite par un pod, liée ensuite à un PV |

Un pod ne référence jamais un PV directement : il monte un PVC, qui se lie (bind) à un PV compatible (taille, mode d'accès, classe).

## Pourquoi EFS et pas un disque local (EBS-like)

EFS (Elastic File System) est un système de fichiers **réseau (NFS)**, monté simultanément par plusieurs nœuds — contrairement à un disque bloc (EBS) qui n'est attachable qu'à une seule VM à la fois. C'est indispensable ici car :

- le pod de base de données peut être replanifié sur n'importe quel worker après un redémarrage/redéploiement ;
- EFS étant partagé et accessible depuis les 3 nœuds, le volume "suit" le pod peu importe où il atterrit.

Mode d'accès à utiliser : `ReadWriteMany` (RWX) — EFS le permet nativement (contrairement à la plupart des disques blocs qui ne font que `ReadWriteOnce`).

## Deux approches d'intégration

### Option A — EFS CSI Driver (recommandé)

Le driver officiel AWS (`aws-efs-csi-driver`) permet un provisioning **dynamique** : tu déclares une `StorageClass` pointant vers le système de fichiers EFS partagé, et chaque `PVC` obtient automatiquement un sous-répertoire dédié dans l'EFS.

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: efs-sc
provisioner: efs.csi.aws.com
parameters:
  provisioningMode: efs-ap        # access points, un sous-dossier isolé par PVC
  fileSystemId: fs-xxxxxxxx        # EFS partagé fourni au groupe
  directoryPerms: "700"
```

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: db-data
spec:
  accessModes: ["ReadWriteMany"]
  storageClassName: efs-sc
  resources:
    requests:
      storage: 5Gi
```

### Option B — Montage NFS manuel via Ansible + PV statique

Si le driver CSI est trop complexe à installer dans le temps imparti : monter l'EFS en NFS directement sur les nœuds (rôle Ansible), puis déclarer un `PersistentVolume` statique de type `nfs` pointant vers ce montage, lié ensuite par un PVC.

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: db-data-pv
spec:
  capacity:
    storage: 5Gi
  accessModes: ["ReadWriteMany"]
  nfs:
    server: <dns-efs>.efs.<region>.amazonaws.com
    path: /db-data
```

Le driver CSI est la solution la plus "Kubernetes-native" (provisioning dynamique, gestion du cycle de vie) — à privilégier si le temps le permet, sinon le montage NFS statique est parfaitement défendable pour ce lab.

## Intégration avec le pod de base de données

```yaml
volumes:
  - name: data
    persistentVolumeClaim:
      claimName: db-data
containers:
  - name: postgres
    volumeMounts:
      - name: data
        mountPath: /var/lib/postgresql/data
```

Si tu utilises le chart officiel PostgreSQL/MySQL (Helm, chapitre 11), la configuration du PVC se fait généralement via les `values.yaml` du chart (`persistence.enabled: true`, `persistence.storageClass: efs-sc`).

## Test de persistance à démontrer

```bash
kubectl exec -it <pod-db> -- psql -c "INSERT INTO ..."
kubectl delete pod <pod-db>          # le pod est recréé par le StatefulSet/Deployment
kubectl exec -it <nouveau-pod-db> -- psql -c "SELECT ..."   # la donnée est toujours là
```

## Points de vigilance

- EFS a une latence plus élevée qu'un disque bloc local — normal pour un NFS, pas un problème en soi pour ce projet.
- Attention aux **droits UNIX** sur les points de montage EFS (souvent source de `Permission denied` au premier démarrage du conteneur DB) — `directoryPerms` sur l'Access Point ou un `initContainer` `chown` peuvent être nécessaires.
- "Survivre à la suppression complète du cluster" n'est pas demandé — mais anticipe quand même : les données restent physiquement sur l'EFS tant que tu ne le vides pas, donc un rebuild complet du cluster + réattachement du même PV pourrait quand même les retrouver (bonus naturel, pas un objectif).

## À retenir pour la soutenance

Démo simple et efficace : insérer une donnée, supprimer le pod, montrer que la donnée est toujours là après recréation — et expliquer pourquoi EFS (RWX, multi-nœuds) est nécessaire ici plutôt qu'un disque bloc classique.
