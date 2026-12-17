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

## Jour 4 – DAST, non-régression, performance du pipeline
