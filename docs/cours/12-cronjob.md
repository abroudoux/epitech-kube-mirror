# 12 — CronJob Kubernetes ⚠ imposé

## Pourquoi ce chapitre

Le sujet impose un `CronJob` qui répond à "un vrai besoin opérationnel" : sauvegarde de volume, tâche de maintenance, ou rapport planifié. Le cadrage laisse ce choix ouvert (§5, "À décider") mais le critère de validation (jalon J7) est clair : "le CronJob s'exécute correctement" et "son résultat ou son effet peut être vérifié" — pas juste "il existe dans le cluster".

## Job vs CronJob

- `Job` : exécute un pod jusqu'à complétion (une tâche ponctuelle), avec gestion des retries (`backoffLimit`) et du parallélisme.
- `CronJob` : crée des `Job` selon un planning cron (`* * * * *`), en gérant l'historique (`successfulJobsHistoryLimit`/`failedJobsHistoryLimit`) et les chevauchements (`concurrencyPolicy`).

## Anatomie d'un CronJob

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: db-backup
  labels:
    app.kubernetes.io/component: backup
spec:
  schedule: "0 2 * * *"          # tous les jours à 2h
  concurrencyPolicy: Forbid       # pas deux backups en parallèle
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 3
  jobTemplate:
    spec:
      backoffLimit: 2
      template:
        spec:
          restartPolicy: OnFailure
          containers:
            - name: backup
              image: registry.example.com/db-backup-tool:1.0.0
              command: ["/bin/sh", "-c", "pg_dump ... > /backup/dump-$(date +%F).sql.gz"]
              volumeMounts:
                - name: backup-storage
                  mountPath: /backup
              resources:
                requests: { cpu: 50m, memory: 64Mi }
                limits: { cpu: 200m, memory: 256Mi }
          volumes:
            - name: backup-storage
              persistentVolumeClaim:
                claimName: backup-data   # sur l'EFS partagé, chapitre 06
```

## Trois idées de besoin réel, cohérentes avec ce projet

1. **Sauvegarde de la base de données** (le plus pertinent ici, en lien direct avec le chapitre 06 stockage EFS) : `pg_dump`/`mysqldump` planifié vers un volume ou vers un stockage distinct, avec rotation des anciens dumps.
2. **Tâche de maintenance** : purge des vieux dumps de backup (>N jours), vacuum/analyze périodique sur la base, nettoyage de logs applicatifs.
3. **Rapport planifié** : génération périodique d'un résumé (ex. requête sur les métriques Prometheus via son API, ou export d'un état applicatif) envoyé quelque part (fichier, webhook).

La sauvegarde de la base de données est le choix le plus naturel dans ce projet : elle a un lien direct et démontrable avec la persistance EFS déjà mise en place (chapitre 06), et sa preuve de fonctionnement est simple à montrer.

## Comment le rendre "vérifiable" (le vrai critère)

- Le job doit produire un **artefact observable** : un fichier de dump daté et non vide sur le volume, ou une ligne de log explicite.
- Prépare une commande de vérification simple à montrer en soutenance :

```bash
kubectl get cronjob db-backup
kubectl get jobs -l job-name=db-backup   # ou selon le label du CronJob
kubectl logs job/db-backup-<timestamp>
kubectl exec -it <pod-debug> -- ls -la /backup   # preuve du fichier généré
```

- Idéalement, déclenche-le manuellement pendant la démo plutôt que d'attendre le planning :

```bash
kubectl create job --from=cronjob/db-backup db-backup-manual-test
```

## Points de vigilance

- `restartPolicy: OnFailure` (ou `Never`) est obligatoire pour un `Job`/`CronJob` — `Always` (par défaut sur un Pod classique) n'est pas autorisé ici.
- Applique aussi les best practices générales (chapitre 01) : labels standards, `resources.requests/limits`.
- Si le CronJob touche à des identifiants de base de données, il doit consommer un `Secret` (chapitre 05) — jamais un mot de passe en clair dans la commande ou l'image.

## À retenir pour la soutenance

Déclenche le CronJob manuellement en direct, montre le job créé, ses logs, et la preuve concrète de son effet (fichier de backup présent et daté) — pas seulement "il est planifié".
