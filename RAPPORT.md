# Rapport de TP – CI/CD M1

Nom(s) : Ryoshuwinner / Childew23
Dépôt : https://github.com/Ryoshuwinner/vincitasks

## Jour 1 – Contrôle des changements et premier pipeline

### Règles de protection activées sur `main` et justification

| Règle | Justification |
|---|---|
| **Restrict deletions** | Empêche la suppression accidentelle ou malveillante de la branche principale, qui contiendrait l'historique de référence du projet. |
| **Block force pushes** | Interdit de réécrire l'historique publié sur `main`, ce qui rendrait les clones des autres contributeurs incohérents. |
| **Require a pull request before merging** | Toute modification passe par une revue de code, ce qui détecte les bugs et les régressions avant qu'ils n'atteignent la branche stable. |
| **Dismiss stale pull request approvals when new commits are pushed** | Une nouvelle poussée peut introduire des changements que le relecteur n'a pas vus ; invalider l'approbation oblige à re-valider le code modifié. |
| **Require review from Code Owners** | Les propriétaires de code (définis dans CODEOWNERS) sont automatiquement sollicités pour les fichiers qu'ils maintiennent, ce qui garantit un regard expert sur les parties critiques. |
| **Require conversation resolution before merging** | Aucun commentaire de revue ne peut rester sans réponse, évitant de fusionner du code avec des problèmes signalés mais non traités. |

> **Note (travail en binôme) :** Le nombre d'approbations requis est fixé à 1. Chaque PR doit être approuvée par le binôme avant la fusion.

### Preuve du refus de push direct (étape 4)

Commande exécutée : `git push` depuis `main` après ajout d'un commit de test.  
Annulation effectuée avec : `git reset --hard origin/main`.

![Refus de push direct sur main](pushdenied.png)

### Durée du pipeline – mesures de cache pip (étape 11)

Durée totale du job : ~30 secondes. Durée du job `lint` (ruff) : 10-15 secondes pour toutes les exécutions (pas de cache pip significatif sur ce job vu la faible quantité de dépendances).

| Passage | Durée `pip install` (job `test`) |
|---|---|
| 1er run (sans cache) | 23 s |
| 2e run (cache restauré) | 8 s |
| 3e run (cache restauré) | 8 s |

Le cache réduit le temps d'installation de 23 s à 8 s (gain de ~65 %). Dès le 2e run, les wheels sont restaurées depuis le cache du runner sans téléchargement réseau, ce qui accélère chaque PR et réduit la charge sur PyPI.

### Difficultés rencontrées

- Le commit de l'étape 2 (`ajout de CODEOWNERS étape 2`) ne respectait pas le format Conventional Commits ; à corriger via un `git commit --amend` ou en le mentionnant comme point d'amélioration.
- Sur Linux Mint 21.3, `python3.12-venv` n'était pas installable sans ajouter le PPA `deadsnakes/ppa`.

## Jour 2 – Build, versionnement et déploiement continu

### Infrastructure cible

Le déploiement cible un **Raspberry Pi 5** exposé publiquement via la Freebox :

- Hôte public : `ryoshufan.freeboxos.fr` (redirection de port Freebox)
- Port SSH : `31111` (NAT → port 22 du Pi en `192.168.1.70`)
- Utilisateur SSH : `pi`
- Docker installé sur le Pi, images tirées depuis GHCR

Commande de connexion : `ssh -p 31111 pi@ryoshufan.freeboxos.fr`

Les jobs `deploy-recette` et `deploy-production` du pipeline se connectent au Pi via SSH (clé dans le secret `DEPLOY_SSH_KEY`, port dans `DEPLOY_SSH_PORT`) et y exécutent `docker pull` + `docker run`. Le smoke test interroge l'API via SSH (`curl http://localhost:8000/health` exécuté sur le Pi).

### TP 2A — Dockerfile multi-stage

#### Comparaison des tailles d'image

| Image de base | Tag local | Taille mesurée |
|---|---|---|
| `python:3.12-slim` (multi-stage) | `vincitasks:slim` | **132 MB** |
| `python:3.12` (image complète) | `vincitasks:full` | **1,17 GB** |

L'image `slim` est **~9× plus légère**. La différence vient de l'absence des outils de compilation, bibliothèques de développement et fichiers de documentation dans l'image `slim`. L'étape multi-stage réduit encore la surface d'attaque en ne copiant que les packages installés sans conserver pip ni ses caches.

#### Résultat du test local

```
$ docker build --build-arg APP_VERSION=0.0.1-local -t vincitasks:local .
$ docker run -d --name vt -p 8000:8000 vincitasks:local
$ curl http://localhost:8000/health
{"status":"ok","version":"0.0.1-local"}
$ docker exec vt id
uid=10001(appuser) gid=10001(appgroup) groups=10001(appgroup)
$ docker rm -f vt
```

### TP 2A — Image publiée sur GHCR (étape 4)

#### Digest sha256 de l'image v1.2.0 (dernière version multi-arch)

```
ghcr.io/ryoshuwinner/vincitasks@sha256:b22ef95fa25896a5570403290d8ab991ff1894674fd0abe24028fadc853d01a3
```

> Note : `v1.0.0` a été buildée avant l'ajout du support multi-arch (`linux/amd64,linux/arm64`) et ne peut pas être tirée sur le Raspberry Pi (arm64). Le digest ci-dessus correspond à `v1.2.0`, première version multi-arch stable.

#### Tag vs Digest — différence en deux phrases

Un **tag** (`1.0.0`, `sha-abc1234`) est un pointeur muable : il peut être réattribué à une autre image sans avertissement. Un **digest** (`sha256:abc123...`) est l'empreinte cryptographique immuable du contenu de l'image ; il garantit que l'on tire exactement le même artefact, même si le tag a été mis à jour entre-temps.

### TP 2B — Environnements GitHub

| Environnement | Protection configurée |
|---|---|
| `recette` | Aucune règle d'approbation ; branches autorisées : `main` et `v*` |
| `production` | Approbation obligatoire (reviewer requis) ; branches autorisées : `main` et `v*` |

Le job `deploy-production` est bloqué jusqu'à approbation manuelle sur GitHub Actions, ce qui représente le contrôle humain avant tout changement en production.

#### Capture — attente d'approbation

![Écran d'attente d'approbation du déploiement production](attente approb.png)

#### Capture — résumé de déploiement

![Résumé de déploiement généré dans GitHub Actions Step Summary](tableau.png)

### TP 2C — Release v1.1.0 et justification semver

La version `v1.1.0` est un **incrément mineur** (le chiffre du milieu passe de 0 à 1) car l'ajout du champ `priorite` sur les tâches est une **nouvelle fonctionnalité rétro-compatible** : les clients existants peuvent ignorer ce champ, et aucune interface existante n'est modifiée ni supprimée. Selon SemVer, un incrément de patch (`1.0.1`) aurait été réservé à une correction de bug ; un incrément majeur (`2.0.0`) aurait signalé une rupture de compatibilité.

### TP 2C — Exercice de rollback (étape 10)

**Scénario :** `v1.1.0` déclarée défectueuse, retour à `v1.0.0`.

| Événement | Heure |
|---|---|
| Décision de rollback | 16:44:40 UTC+1 |
| Lancement du workflow `Rollback production` | 16:44:40 UTC+1 |
| Smoke test réussi sur `v1.0.1` | 16:44:58 UTC+1 |
| **Temps de restauration total** | **18 secondes** |

#### Pistes pour réduire le temps de restauration

1. **Pré-télécharger les images candidates sur le Pi** : un cron job ou un hook post-déploiement qui fait `docker pull` de la version N-1 évite le temps de téléchargement lors du rollback.
2. **Automatiser l'approbation pour les rollbacks d'urgence** : créer un environnement `production-hotfix` sans reviewers (ou avec auto-approve limité à certains acteurs) activable uniquement par les membres du groupe `on-call`, pour court-circuiter l'attente humaine en dehors des heures ouvrées.

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

### Étape 1 — Inventaire des secrets (gitleaks + bandit)

Commande exécutée : `gitleaks git -v` sur l'historique complet du dépôt.

#### Leaks détectés par le job `secrets` (workflow Security)

![Leaks interceptés par gitleaks dans le pipeline CI](images/leaks%20attrapé.png)

| Fichier et ligne | Règle gitleaks | Vrai secret ou faux positif ? | Justification |
|---|---|---|---|
| `app/config.py` (ligne 7) | `generic-api-key` | **Vrai secret** (fictif) | `SECRET_KEY = "vinci-super-secret-key-2026"` — valeur en dur dans le code source, commitée dans l'historique |
| `app/config.py` (ligne 8) | `aws-access-token` | **Vrai secret** (fictif) | `STORAGE_ACCESS_KEY_ID = "AKIAZ7VINCITASKS0001"` — format Access Key ID AWS reconnu par gitleaks |
| `app/config.py` (ligne 9) | `aws-secret-access-key` | **Vrai secret** (fictif) | `STORAGE_SECRET_ACCESS_KEY = "u7Kp2QxV9sLm4Rt8Wy1Zb6Nc3Hd5Fg0Je2Ka9Pq"` — 40 caractères, format typique d'une clé secrète AWS |

Bandit (`bandit -r app wsgi.py`) lève également une alerte **B105** (*hardcoded_password_string*) sur les mêmes lignes. Les deux outils détectent les mêmes secrets car ils utilisent des patterns similaires (expressions régulières sur des noms de variables contenant `KEY`, `SECRET`, `PASSWORD`), mais avec des approches différentes : gitleaks analyse l'entropie et le contexte Git complet (y compris l'historique), tandis que Bandit fait une analyse statique AST ligne par ligne. Bandit manque donc les secrets supprimés dans des commits antérieurs, que gitleaks trouve dans l'historique.

### Étape 2 — Procédure de remédiation

**Procédure à appliquer si ces secrets étaient réels :**

1. **Révoquer en premier** (avant toute autre action) : désactiver la clé AWS `AKIAZ7VINCITASKS0001` dans la console IAM, régénérer `SECRET_KEY` et `STORAGE_SECRET_ACCESS_KEY`. La révocation est prioritaire car tant que les secrets sont actifs, chaque seconde compte.

2. **Évaluer l'exposition** : vérifier les logs CloudTrail / accès S3 sur les 90 derniers jours pour détecter tout usage anormal des credentials. Si le dépôt est public, considérer que les secrets sont compromis dès le premier commit.

3. **Qui prévenir** :
   - L'équipe sécurité / RSSI immédiatement (délai R1 : 24 h max)
   - Le responsable infrastructure (pour vérifier les accès AWS)
   - Si données personnelles exposées : DPO pour évaluation RGPD

4. **Nouveaux secrets** : générer de nouveaux credentials, les stocker dans GitHub Secrets (environnement `production`) et ne plus jamais les mettre dans le code.

5. **Vérification** : relancer `gitleaks git -v` et `bandit` pour confirmer l'absence de nouveaux secrets.

**Réécriture de l'historique Git — analyse :**

| Aspect | Réécriture (`git filter-repo`) | Pas de réécriture |
|---|---|---|
| Avantages | Supprime le secret du dépôt clonable ; réduit le risque pour les nouveaux clones | Simplicité, pas de divergence pour les contributeurs existants |
| Risques | Casse tous les clones existants ; SHA de commits modifiés ; nécessite un force-push sur toutes les branches | Le secret reste dans l'historique et peut être récupéré par `git checkout` |
| Ce que ça ne résout pas | Si le dépôt était public, le secret a potentiellement été indexé par des scanners (GitHub Secret Scanning, truffleHog...). La révocation immédiate est la seule protection réelle. | — |

**Conclusion** : la révocation rend le secret inutile, ce qui est l'objectif principal. La réécriture est un complément utile pour les nouveaux clones, mais ne remplace pas la révocation et génère une dette opérationnelle significative. Sur ce dépôt pédagogique, les secrets étant fictifs, la réécriture n'est pas nécessaire ; les empreintes sont listées dans `.gitleaksignore`.

### Étape 4 — Pourquoi gitleaks échoue-t-il même après suppression des secrets ?

Gitleaks en mode `git` scanne l'**historique complet** du dépôt (option `fetch-depth: 0`). Même si les valeurs en dur ont été retirées du code dans un commit récent, elles restent présentes dans les blobs des commits antérieurs. Le job `secrets` les détecte donc encore. Le fichier `.gitleaksignore` liste les empreintes de ces secrets révoqués pour désactiver les alertes résiduelles sans supprimer l'historique.

#### Capture — hook pre-commit refusant un commit avec un faux token `ghp_`

![Hook pre-commit gitleaks refusant un commit contenant un token GitHub](images/gitleaks_refus.png)

### Étape 9 — Corrections de sécurité (TDD)

#### Injection SQL — `/tasks/search` (CWE-89)

**Ancien code :**
```python
query = "SELECT * FROM tasks WHERE title LIKE '%" + q + "%'"
rows = get_db().execute(query).fetchall()
```

**Nouveau code :**
```python
rows = get_db().execute(
    "SELECT * FROM tasks WHERE title LIKE ?", (f"%{q}%",)
).fetchall()
```

Test écrit en premier (`test_search_sql_injection_renvoie_zero_tache`) : échouait sur l'ancien code (renvoyait toutes les tâches avec `' OR '1'='1`), passe sur le nouveau.

#### Désérialisation YAML non sécurisée — `/tasks/import` (CWE-502)

**Ancien code :**
```python
data = yaml.load(request.get_data(as_text=True), Loader=yaml.Loader)
```

**Nouveau code :**
```python
data = yaml.safe_load(request.get_data(as_text=True))
```

`yaml.Loader` permet l'exécution de code Python arbitraire via `!!python/object/apply:os.system`. `yaml.safe_load` refuse ces tags et renvoie une `YAMLError` interceptée → HTTP 400.

Test (`test_import_yaml_unsafe_payload_refuse`) : échouait sur l'ancien code (exécutait `id` ou levait une exception non gérée), passe sur le nouveau (HTTP 400 propre).

#### Serveur de développement — `wsgi.py`

**Ancien code :**
```python
app.run(host="0.0.0.0", port=8000, debug=True)
```

**Nouveau code :**
```python
app.run(host="127.0.0.1", port=8000, debug=False)
```

`debug=True` expose le débogueur Werkzeug interactif (exécution de code arbitraire via le PIN). `0.0.0.0` expose le serveur de développement sur toutes les interfaces. En production, gunicorn est utilisé (voir `CMD` dans le Dockerfile).

---

### Étape 12 — Matrice de conformité PSSI (R1–R10)

| Règle | Contrôle automatisé | Où dans le pipeline | Preuve produite | Limite / Risque résiduel |
|---|---|---|---|---|
| **R1** – Aucun secret dans le code ni l'historique ; révocation sous 24 h | gitleaks-action (job `secrets`) + pre-commit hook gitleaks | `security.yml` / pre-commit | Workflow échoue si secret détecté ; `.gitleaksignore` liste les révoqués | L'historique contient encore les blobs des commits passés ; gitleaks ne peut pas vérifier que la révocation a eu lieu côté fournisseur |
| **R2** – Revue par un tiers + approbation tracée avant prod | Branch protection (`Require PR`, `Dismiss stale reviews`, `Require CODEOWNERS review`) + environnement `production` avec reviewer requis | Paramètres GitHub (hors pipeline) | Merge log GitHub, historique des approbations | Ne couvre pas les push directs via API si les protections sont contournées par un admin |
| **R3** – Aucune vuln haute/critique corrigeable en prod | pip-audit + Trivy (fs + image), `exit-code: 1`, `ignore-unfixed: true` | `security.yml` jobs `sca` et `image` | Logs workflow bloquants ; Trivy exit-code ≠ 0 empêche le merge | Les vulns sans correctif (`ignore-unfixed: true`) ne bloquent pas ; nécessite une dérogation documentée dans `.trivyignore` |
| **R4** – Analyse statique à chaque modif ; medium bloquant | Bandit (`--severity-level medium`) bloquant + Semgrep (rapport SARIF non bloquant) | `security.yml` jobs `bandit` et `sast` | Bandit fait échouer le job ; rapport Semgrep visible dans l'onglet Security | Semgrep non bloquant pour éviter les faux positifs ; les règles Bandit couvrent surtout Python standard, pas les frameworks |
| **R5** – Image conteneur minimale, sans root, analysée avant publication | Dockerfile multi-stage sur `python:3.12-slim`, `USER 10001`, Trivy scan avant push | `security.yml` job `image` + Dockerfile | Trivy exit-code ; `docker exec id` → `uid=10001` | L'image de base `python:3.12-slim` peut contenir des vulns OS sans correctif ; Dependabot surveille les mises à jour hebdomadaires |
| **R6** – SBOM produit et conservé à chaque version | Trivy génère un SBOM CycloneDX archivé 90 jours via `upload-artifact` | `security.yml` job `image` | Artefact `sbom-<sha>.cdx.json` dans GitHub Actions (90 jours) | Le SBOM couvre les packages détectés par Trivy ; les dépendances systèmes non packagées peuvent manquer |
| **R7** – Moindre privilège ; secrets dans un coffre | `permissions: {}` au niveau workflow + permissions minimales par job ; secrets dans GitHub Secrets (environnement `production`) | Tous les workflows (`ci.yml`, `cd.yml`, `security.yml`) | YAML des workflows auditables ; secrets jamais visibles dans les logs | GitHub Secrets n'est pas un vrai coffre-fort (pas de rotation automatique, pas d'audit d'accès granulaire) ; idéalement HashiCorp Vault ou AWS Secrets Manager |
| **R8** – Dérogation justifiée, validée RSSI, ≤ 30 jours | `.trivyignore` avec commentaires obligatoires (CVE, justification, validé par, expiration) | `security.yml` jobs `sca` et `image` (lit `.trivyignore`) | Fichier `.trivyignore` versionné et auditable | La date d'expiration n'est pas vérifiée automatiquement ; un CVE pourrait rester ignoré après expiration sans alerte |
| **R9** – Tests de sécurité dynamiques en recette avant prod | **Non couverte** par le pipeline actuel | — | — | **Proposition** : ajouter un job DAST avec OWASP ZAP (`zaproxy/action-baseline@v0.12.0`) dans `security.yml`, déclenché après `deploy-recette` et avant `deploy-production` |
| **R10** – Logs et preuves conservés ≥ 90 jours | `retention-days: 90` sur les artefacts (`upload-artifact`) ; logs GitHub Actions conservés 90 jours par défaut | `security.yml` job `image` (SBOM) ; paramètre GitHub Actions | Artefacts SBOM avec `retention-days: 90` ; rapports JUnit avec `retention-days` par défaut | Les logs de workflow GitHub gratuit sont conservés 90 jours ; au-delà, nécessite un export vers S3 ou un SIEM |



## Jour 4 – DAST, non-régression, performance du pipeline