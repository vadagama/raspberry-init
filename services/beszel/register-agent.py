import getpass
import json
import secrets
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener
from uuid import uuid4


API = build_opener(ProxyHandler({}))
SOCKET_PATH = "/beszel_socket/beszel.sock"


def request(path, body=None, token=None):
    headers = {}
    if token:
        headers["Authorization"] = token
    if body is not None:
        headers["Content-Type"] = "application/json"
        body = json.dumps(body).encode()
    with API.open(Request(f"http://127.0.0.1:8090{path}", body, headers), timeout=15) as response:
        content = response.read()
        return json.loads(content) if content else None


def find_record(collection, expression, token):
    query = urlencode({"filter": expression, "perPage": 1})
    records = request(f"/api/collections/{collection}/records?{query}", token=token)["items"]
    return records[0] if records else None


def write_private(path, value):
    with NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as temp:
        temp_path = Path(temp.name)
        try:
            temp.write(value + "\n")
            temp.close()
            temp_path.replace(path)
        finally:
            temp_path.unlink(missing_ok=True)


def prompt_for_credentials():
    if not sys.stdin.isatty():
        raise ValueError("Для подключения агента к существующему Beszel запустите установку в терминале.")
    return {
        "email": input("Email администратора Beszel: ").strip(),
        "password": getpass.getpass("Пароль администратора Beszel: "),
    }


def authenticate(credentials_file):
    first_run = request("/api/beszel/first-run")["firstRun"]
    if first_run and not credentials_file.exists():
        credentials = {"email": "admin@pi.local", "password": secrets.token_urlsafe(32)}
        write_private(credentials_file, json.dumps(credentials, indent=2))
        print(f"Данные администратора Beszel сохранены в {credentials_file}", flush=True)
    elif credentials_file.exists():
        credentials = json.loads(credentials_file.read_text(encoding="utf-8"))
    else:
        credentials = prompt_for_credentials()

    if first_run:
        request("/api/beszel/create-user", credentials)

    try:
        return request("/api/collections/users/auth-with-password", {
            "identity": credentials["email"], "password": credentials["password"],
        })
    except HTTPError as error:
        if first_run or not credentials_file.exists() or error.code not in (400, 401):
            raise
        credentials = prompt_for_credentials()
        return request("/api/collections/users/auth-with-password", {
            "identity": credentials["email"], "password": credentials["password"],
        })


def register_agent(credentials_file, key_file, token_file):
    auth = authenticate(credentials_file)
    token = auth["token"]
    public_key = request("/api/beszel/info", token=token)["key"].strip()
    system = find_record("systems", f'host = "{SOCKET_PATH}"', token)
    if not system:
        system = request("/api/collections/systems/records", {
            "name": "Raspberry Pi", "host": SOCKET_PATH, "port": "45876",
            "users": auth["record"]["id"],
        }, token)

    fingerprint = find_record("fingerprints", f'system = "{system["id"]}"', token)
    if not fingerprint:
        agent_token = token_file.read_text(encoding="utf-8").strip() if token_file.exists() else ""
        fingerprint = request("/api/collections/fingerprints/records", {
            "system": system["id"], "token": agent_token or str(uuid4()),
        }, token)

    for path, expected in ((key_file, public_key), (token_file, fingerprint["token"])):
        current = path.read_text(encoding="utf-8").strip() if path.exists() else ""
        if current and current != expected:
            raise ValueError(f"{path} не совпадает с настройками Beszel Hub.")
        if not current:
            write_private(path, expected)


def main(services_dir):
    stack = services_dir / "stacks" / "beszel"
    agent_files = (stack / ".agent-key", stack / ".agent-token")
    if not all(path.is_file() and path.stat().st_size for path in agent_files):
        register_agent(services_dir / ".beszel-admin.json", *agent_files)

    env_file = stack / ".env"
    if not env_file.exists():
        write_private(env_file, "COMPOSE_PROFILES=agent")


if __name__ == "__main__":
    try:
        main(Path(sys.argv[1]))
    except HTTPError as error:
        sys.exit(f"Не удалось подключить агента Beszel. API вернул HTTP {error.code}.")
    except (URLError, OSError, ValueError, EOFError) as error:
        sys.exit(f"Не удалось подключить агента Beszel. {error}")
