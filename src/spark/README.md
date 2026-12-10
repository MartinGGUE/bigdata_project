# Couche Gold avec PySpark

Depuis le dépôt ouvert dans VS Code PySpark sur Onyxia, configurer le profil AWS CLI `default` depuis le stockage Onyxia, puis utiliser le chemin `apps.csv` affiché par Hop. Cette commande reproduit le calcul à partir de la sortie Silver utilisée pour le rendu.

```bash
spark-submit --master 'local[2]' \
  --conf spark.ui.enabled=false --conf spark.ui.showConsoleProgress=false \
  src/spark/build_gold.py \
  's3://user-s-chupin-ece/google-play/silver/hop/20261209T132429Z-MQ3HxLCM/apps.csv' \
  's3://user-s-chupin-ece/google-play/gold/pyspark'
```

Spark lit le CSV avec un schéma explicite et écrit un Parquet à raison d'une ligne par couple `category` et `app_type`. `rated_apps` donne l'effectif et `avg_rating` la note moyenne, arrondie à quatre décimales. La somme des effectifs est contrôlée par rapport à Silver. La commande affiche un extrait pour `GAME`, à comparer avec la vérification DuckDB.

Le calcul utilise deux threads dans le pod PySpark Onyxia. L'AWS CLI transfère le CSV Silver vers le pod, puis charge le Parquet Spark sur S3 et le relit pour en vérifier le contenu octet par octet. Chaque relance écrit sous `gold/pyspark/<identifiant-exécution>/ratings_by_category.parquet` et affiche son URI.
