# Nettoyage Google Play avec Apache Hop

Le pipeline `clean-google-play.hpl` produit les données d'entrée de l'analyse PySpark. Il lit le CSV brut, conserve la première occurrence de chaque ligne identique sur les 13 champs d'origine, vérifie les notes et les prix, et sépare les lignes exploitables des rejets. Une note doit être comprise entre 1 et 5. Le prix sert à déterminer le type gratuit ou payant lorsque le type source manque. Les rejets portent une raison et le numéro de l'enregistrement source, hors en-tête.

## Exécution sur Onyxia

Depuis le dépôt ouvert dans VS Code PySpark, utiliser le profil AWS CLI `default` d'Onyxia et le déploiement `hop-web` (Apache Hop 2.19.0, projet `hop-project`, configuration `local`). Le terminal doit pouvoir lire le stockage S3 et exécuter des commandes dans le pod Hop du même namespace.

```bash
bash src/hop/run-google-play.sh s3://user-s-chupin-ece/google-play
```

La commande lit `raw/googleplaystore.csv`, exécute Hop dans Kubernetes, vérifie les comptes et les types, puis publie les résultats sous `silver/hop/<identifiant-exécution>/`. Elle affiche les URI et les sommes SHA-256 vérifiées par relecture sur S3. Une relance crée un nouveau préfixe. Le journal complet de Hop figure dans le répertoire de travail annoncé par le script.

- `apps.csv` contient `source_row`, `app_name`, `category`, `app_type`, `rating` et `price_usd`.
- `rejected.csv` contient les champs bruts ainsi que `source_row` et `quality_status`.

Sur le CSV du projet, le pipeline produit 8 892 lignes exploitables et 1 949 rejets (483 doublons, 1 ligne mal formée et 1 465 notes manquantes après déduplication).
