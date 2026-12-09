# bigdata_project

## Jeu de données

- **Nom** — Google Play Store Apps, collecte de Lavanya Gupta.
- **Source** — [Fiche du jeu de données sur Kaggle](https://www.kaggle.com/datasets/lava18/google-play-store-apps).
- **Licence** — [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **Téléchargement** — 9 décembre 2026.
- **Fichier brut** — [data/raw/googleplaystore.csv](data/raw/googleplaystore.csv), 1360155 octets, extrait de l’archive Kaggle sans transformation.
- **SHA-256** — 3e438f48161961933d26e99a8d9fc8ed79edfaa9fb34f8838e1ab4ec7a9fab91.

## Question du projet

Les applications gratuites sont-elles mieux notées que les applications payantes dans une même catégorie du Google Play Store ? Nous comparerons les notes moyennes et les effectifs pour chaque catégorie.

## Chemins S3

- Fichier brut — `s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv`.

## Reproduire le dépôt du CSV brut

Dans le terminal VS Code PySpark sur Onyxia, ouvrir le dépôt `MartinGGUE/bigdata_project` et utiliser le profil AWS CLI `default` configuré depuis les détails du profil S3 d’Onyxia.

```bash
(
  set -euo pipefail
  raw_file=data/raw/googleplaystore.csv
  raw_uri=s3://user-s-chupin-ece/google-play/raw/googleplaystore.csv

  aws s3 --profile default cp "$raw_file" "$raw_uri"
  aws s3 --profile default ls "$raw_uri"

  local_sha=$(sha256sum "$raw_file" | cut -d ' ' -f1)
  remote_sha=$(aws s3 --profile default cp "$raw_uri" - | sha256sum | cut -d ' ' -f1)
  test "$local_sha" = "$remote_sha"
  printf 'SHA-256 vérifié : %s\n' "$remote_sha"
)
```

Le fichier déposé doit faire **1 360 155 octets**. Les deux empreintes SHA-256 doivent être identiques.
