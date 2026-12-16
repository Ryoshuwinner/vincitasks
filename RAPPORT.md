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

> ⚠️ Capture d'écran à ajouter ici.  
> Commande exécutée : `git push` depuis `main` après ajout d'un commit de test.  
> Résultat attendu : `GH013: Repository rule violations found` / `protected branch hook declined`.  
> Annulation effectuée avec : `git reset --hard origin/main`.

### Durée du pipeline – mesures de cache pip (étape 11)

| Passage | Durée `pip install` |
|---|---|
| Sans cache (1er run) | *(à relever dans GitHub Actions)* |
| Avec cache – 1er passage | *(à relever)* |
| Avec cache – 2e passage | *(à relever)* |

> Le cache est activé via `cache: pip` sur `actions/setup-python`. Le gain attendu est significatif dès le 2e passage (téléchargement évité, restauration depuis le cache du runner).

### Durée totale du job et feedback (étape 8-9)

> Durée totale du job : *(à relever dans l'onglet Actions)*  
> Durée de l'étape `pip install` : *(à relever)*  
> Délai entre le push et la détection de l'échec de test : environ la durée du job. Cette durée est critique pour l'équipe : plus elle est courte, plus les développeurs obtiennent un retour rapide et peuvent corriger une régression avant qu'elle ne bloque d'autres personnes.

### Difficultés rencontrées

- Le commit de l'étape 2 (`ajout de CODEOWNERS étape 2`) ne respectait pas le format Conventional Commits ; à corriger via un `git commit --amend` ou en le mentionnant comme point d'amélioration.
- Sur Linux Mint 21.3, `python3.12-venv` n'était pas installable sans ajouter le PPA `deadsnakes/ppa`.

## Jour 2 – Build, versionnement et déploiement continu

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

## Jour 4 – DAST, non-régression, performance du pipeline
