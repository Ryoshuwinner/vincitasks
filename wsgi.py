from app import create_app

app = create_app()

if __name__ == "__main__":
    # debug=False et écoute sur localhost uniquement (pas 0.0.0.0)
    # En production, l'application est servie par gunicorn (voir Dockerfile)
    app.run(host="127.0.0.1", port=8000, debug=False)
