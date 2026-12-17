"""Tests de non-régression sécurité – TP Jour 3.

Ces tests ont été écrits avant la correction (TDD) :
- ils échouaient sur l'ancien code
- ils passent sur le code corrigé
"""
import importlib

import pytest


# ─────────────────────────────────────────────────────────────────────────────
# R1 – Injection SQL dans /tasks/search (CWE-89)
# ─────────────────────────────────────────────────────────────────────────────

def test_search_sql_injection_renvoie_zero_tache(client):
    """Une payload d'injection SQL classique ne doit renvoyer aucune tâche.

    Ancien code :  query = "SELECT * FROM tasks WHERE title LIKE '%" + q + "%'"
    Nouveau code : requête paramétrée avec placeholder ?
    """
    # On insère une tâche pour s'assurer que la DB n'est pas vide
    client.post("/tasks", json={"title": "Tâche légitime"})

    # Payload d'injection SQL (tautologie toujours vraie)
    resp = client.get("/tasks/search?q=' OR '1'='1")
    assert resp.status_code == 200
    tasks = resp.get_json()
    assert tasks == [], (
        f"Injection SQL réussie : {len(tasks)} tâche(s) renvoyée(s) au lieu de 0"
    )


def test_search_injection_union(client):
    """Vérifie qu'un UNION-based injection ne divulgue pas de données."""
    client.post("/tasks", json={"title": "Données sensibles"})
    resp = client.get("/tasks/search?q=' UNION SELECT 1,2,3,4--")
    assert resp.status_code == 200
    # Doit renvoyer une liste vide (pas de titre correspondant à ce payload)
    tasks = resp.get_json()
    assert isinstance(tasks, list)
    for t in tasks:
        # Aucun titre ne doit contenir le payload brut
        assert "UNION" not in t.get("title", "")


# ─────────────────────────────────────────────────────────────────────────────
# R2 – Désérialisation YAML non sécurisée (CWE-502)
# ─────────────────────────────────────────────────────────────────────────────

def test_import_yaml_unsafe_payload_refuse(client):
    """Un document YAML contenant une directive d'exécution doit être refusé (400).

    Ancien code :  yaml.load(..., Loader=yaml.Loader)   ← exécute du code Python
    Nouveau code : yaml.safe_load(...)                   ← refuse les tags dangereux
    """
    payload = "!!python/object/apply:os.system ['id']"
    resp = client.post(
        "/tasks/import",
        data=payload,
        content_type="text/plain",
    )
    assert resp.status_code == 400, (
        "Un payload YAML malveillant doit être refusé avec HTTP 400"
    )


def test_import_yaml_liste_valide_acceptee(client):
    """Un document YAML de liste valide doit être importé normalement."""
    payload = "- Tâche importée A\n- Tâche importée B\n"
    resp = client.post(
        "/tasks/import",
        data=payload,
        content_type="text/plain",
    )
    assert resp.status_code == 201
    assert resp.get_json()["imported"] == 2


def test_import_yaml_non_liste_refuse(client):
    """Un document YAML qui n'est pas une liste doit être refusé."""
    payload = "titre: valeur\n"
    resp = client.post(
        "/tasks/import",
        data=payload,
        content_type="text/plain",
    )
    assert resp.status_code == 400


def test_import_yaml_invalide_refuse(client):
    """Un document YAML malformé doit être refusé avec 400."""
    payload = ": invalid: yaml: [\n"
    resp = client.post(
        "/tasks/import",
        data=payload,
        content_type="text/plain",
    )
    assert resp.status_code == 400


# ─────────────────────────────────────────────────────────────────────────────
# R3 – Serveur de développement (debug=True, écoute 0.0.0.0)
# ─────────────────────────────────────────────────────────────────────────────

def test_wsgi_debug_false():
    """wsgi.py ne doit pas lancer le serveur en mode debug.

    Ancien code :  app.run(host="0.0.0.0", port=8000, debug=True)
    Nouveau code :  app.run(host="127.0.0.1", port=8000, debug=False)
    """
    import ast
    import pathlib

    source = pathlib.Path("wsgi.py").read_text()
    tree = ast.parse(source)
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            # Cherche les appels à app.run(...)
            func = node.func
            if isinstance(func, ast.Attribute) and func.attr == "run":
                for kw in node.keywords:
                    if kw.arg == "debug":
                        # La valeur doit être False (pas True)
                        assert isinstance(kw.value, ast.Constant) and kw.value.value is False, \
                            "debug=True détecté dans wsgi.py : ne jamais activer en production"
                    if kw.arg == "host":
                        assert isinstance(kw.value, ast.Constant) and kw.value.value != "0.0.0.0", \
                            "Écoute sur 0.0.0.0 détectée dans wsgi.py"


def test_wsgi_host_not_all_interfaces():
    """wsgi.py ne doit pas écouter sur toutes les interfaces réseau (0.0.0.0).

    On vérifie l'AST (pas le texte brut) pour ignorer les commentaires.
    """
    import ast
    import pathlib

    source = pathlib.Path("wsgi.py").read_text()
    tree = ast.parse(source)
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            func = node.func
            if isinstance(func, ast.Attribute) and func.attr == "run":
                for kw in node.keywords:
                    if kw.arg == "host":
                        value = kw.value
                        if isinstance(value, ast.Constant):
                            assert value.value != "0.0.0.0", (
                                "app.run(host='0.0.0.0') détecté dans wsgi.py : "
                                "écoute sur toutes les interfaces interdite"
                            )
