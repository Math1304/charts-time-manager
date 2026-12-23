# Time Manager · exploitation

Les deux applications Argo CD suivent la branche main de ce dépôt. Les valeurs de chart/values/dev.json et prod.json sont mises à jour ensemble pour les deux images de chaque environnement. Chaque image utilise son digest Harbor. Quand la révision est vide, Helm ne génère aucune ressource.

## Activation depuis WSL

Depuis ce clone, lancer « bash prepare.sh dev » après la première publication des images. Le script utilise la clé ~/.ssh/time-manager, vérifie le serveur tm-prod-01, le secret harbor-pull et le certificat, puis initialise les secrets et installe le projet et l'application Argo CD. Il réutilise les secrets existants. Si un seul manque, récupérer les bons secrets avant de recommencer. Saisir le mot de passe sudo du VPS Kubernetes. Ne jamais déposer de secrets dans ce dépôt public.

Vérifier tm-dev dans Argo CD, puis lancer « bash verify.sh dev ». Si la récupération des images échoue, consulter les événements avec sudo kubectl -n tm-dev get events --sort-by=.metadata.creationTimestamp. Ne pas partager les jetons.

Pour PROD, attendre les images de main, lancer « bash prepare.sh prod », contrôler le diff dans Argo CD et synchroniser manuellement tm-prod. Vérifier avec « bash verify.sh prod ». Le retour à une version précédente s'effectue en rétablissant le fichier de valeurs Git de la version voulue, puis en synchronisant. Garder les anciennes images dans Harbor. Le retour arrière Git ne restaure aucune donnée SQL.

## Données

Une base PostgreSQL 18 par namespace utilise un PVC local-path distinct (5 Gi DEV, 20 Gi PROD). Le rôle tm_app est séparé du superutilisateur. Le volume persiste entre les versions. Les scripts 01, 10 et 11 du projet initialisent uniquement une base vide. Aucun utilisateur fictif n'est importé. Le script 03-triggers.sql fait référence à d'anciennes tables et reste exclu, comme dans le Compose de développement. L'audit SQL n'est donc pas installé. Avant tout changement de schéma prévoir une migration versionnée et une sauvegarde indépendante. Ne pas supprimer le PVC pour rejouer l'initialisation.

Les sauvegardes K3s ne couvrent pas les volumes applicatifs. Avant de stocker des données réelles, automatiser un export chiffré hors VPS, tester sa restauration et sauvegarder séparément les secrets. Pour produire une archive ponctuelle au format personnalisé sur le VPS, en session privée, exécuter par exemple

    umask 077
    sudo kubectl -n tm-dev exec tm-postgres-0 -- pg_dump -U postgres -Fc time_manager > "tm-dev-$(date +%F-%H%M%S).dump"

## Intégrations

L'API reçoit FRONTEND_URL, REDIRECT_URI et les variables POSTGRES_*. Pour activer les e-mails et Microsoft, créer dans chaque namespace un Secret tm-integrations avec uniquement SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASSWORD, MAIL_FROM, MICROSOFT_CLIENT_ID, MICROSOFT_CLIENT_SECRET et MICROSOFT_TENANT_ID selon les besoins. Vérifier la compatibilité TLS du serveur de courrier avec email_service.py. Enregistrer dans Entra les redirections https://dev.timemanager5.app/api/auth/callback/microsoft et https://timemanager5.app/api/auth/callback/microsoft. Redémarrer le déploiement tm-backend après modification du secret. Les comptes initiaux et autorisations métier restent à définir.

L'Ingress publie les pages et l'API sur Internet. Le navigateur appelle /api et /me sur le même domaine. Les sous-domaines api et api-dev offrent aussi un accès direct. Vérifier les autorisations applicatives et la politique d'inscription avant d'exposer des données réelles. DEV est lui aussi public. Les vérifications automatiques ne remplacent pas une revue du contrôle d'accès.

## Disponibilité et sauvegardes (chart 0.2.0)

**Avant de fusionner la PR :** les AppProject Argo CD existants n'autorisent pas encore les PDB, VaultStaticSecret, ni les PVC et CronJobs de sauvegarde PROD. Depuis le VPS, appliquer les fichiers argo/dev.yaml et argo/prod.yaml révisés (ou extraire seulement les AppProject si les Application du cluster ont été personnalisées). Vérifier que les permissions sont présentes avec kubectl -n argocd get appproject tm-dev tm-prod -o yaml. Ne pas activer la synchronisation automatique PROD avant validation.

Le chart conserve les digests, les Services, les sélecteurs, les PVC et les secrets existants. Deux réplicas minimum par application, RollingUpdate sans indisponibilité planifiée, probes HTTP sur / (route existante), répartition préférentielle entre nœuds, PDB minAvailable=1. Un VPS unique et PostgreSQL à une instance restent des points uniques de panne. La probe HTTP ne vérifie pas nécessairement la base ; prévoir un endpoint applicatif de readiness dédié et des migrations compatibles avec deux versions simultanées.

Depuis WSL, lancer bash verify.sh dev après synchronisation. Dans un second terminal, lancer bash smoke.sh dev 180 pendant un déploiement GitOps. Vérifier également l'authentification Microsoft et les appels SQL ; le smoke test ne couvre que les réponses HTTP publiques.

### Vault

tm-db, tm-api et harbor-pull sont déjà gérés par les VaultStaticSecret externes (voir prepare.sh). Ne pas remplacer leurs identifiants ni régénérer les mots de passe d'une base existante. Pour les intégrations, le chart sait créer vso-tm-integrations mais cette option est désactivée par défaut. Inspecter le VaultAuth et le chemin KV réels du namespace, créer un chemin dédié aux intégrations DEV ou PROD, autoriser uniquement sa lecture pour le rôle concerné et renseigner MICROSOFT_CLIENT_ID, MICROSOFT_CLIENT_SECRET, MICROSOFT_TENANT_ID (ainsi que les clés SMTP nécessaires) dans Vault, jamais dans Git. Ne pas activer si tm-integrations est déjà géré par une autre ressource. Définir integrationsVault.enabled, authRef, mount et path via des valeurs Helm propres à chaque environnement, séparées des fichiers de digests générés par la CI (par exemple des paramètres Helm Argo CD). Vérifier la réconciliation et les clés du secret sans afficher leurs valeurs. Le redémarrage du backend sur rotation est géré par VSO pour ce secret. Le mot de passe PostgreSQL nécessite une rotation SQL coordonnée ; modifier Vault seul ne suffit pas.

Pour AADSTS50011, ajouter dans Microsoft Entra ID, App registrations > Authentication > Web, les URI de redirection exactes déjà indiquées dans la section Intégrations.

### PROD et supervision

PROD reste non déployé tant que le fichier prod.json est vide. Après publication des digests et bootstrap Vault, synchroniser manuellement. PostgreSQL conserve son PVC de 20 Gi et son init existant. Un CronJob quotidien à 02:00 Europe/Paris exporte la base vers le PVC indépendant tm-postgres-backups (20 Gi, rétention locale d'environ 7 jours). Le PVC est sur le même VPS : ce n'est pas une sauvegarde hors site. Programmer séparément backup-offsite.sh depuis un hôte de confiance vers un stockage indépendant, avec un destinataire GPG configuré, et tester régulièrement la restauration dans une base isolée. Tester le CronJob avec kubectl -n tm-prod create job --from=cronjob/tm-postgres-backup tm-postgres-backup-test puis vérifier ses logs et son statut. Les rôles et secrets doivent être sauvegardés séparément.

Les fichiers monitoring/prometheus-rules.yaml et monitoring/dashboard.json sont hors du chart pour ne pas dépendre de CRD inconnues. Importer le dashboard dans Grafana et sélectionner Prometheus. Appliquer les alertes dans le namespace Prometheus après avoir vérifié la présence du CRD PrometheusRule et ajouté les labels sélectionnés par l'instance Prometheus. kube-state-metrics et les métriques cAdvisor doivent être disponibles. Configurer un destinataire Alertmanager et vérifier la réception. Aucun secret ni URL de destinataire n'est commité.

Après validation PROD, activer explicitement auto-sync avec selfHeal=true et prune=false si souhaité. Appliquer le changement correspondant à argo/prod.yaml et à l'Application réelle ; Argo CD ne surveille que chart/, pas argo/.
