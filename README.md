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
