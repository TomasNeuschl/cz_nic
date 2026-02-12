import json

import requests_mock
from typer.testing import CliRunner

from template_client.cli import app

runner = CliRunner()


def test_cli_list(capsys):
    payload = {
        "items": [
            {
                "uuid": "u1",
                "type": "email",
                "name": "Welcome",
                "create_datetime": "2024-01-01T10:00:00",
                "update_datetime": "2024-01-02T10:00:00",
            }
        ]
    }
    with requests_mock.Mocker() as m:
        m.get("http://example.com/templates/", json=payload)
        result = runner.invoke(app, ["--base-url", "http://example.com/", "list"])
    assert result.exit_code == 0
    out = result.stdout
    assert "u1" in out
    assert "Welcome" in out


def test_cli_get(capsys):
    payload = {
        "uuid": "u1",
        "type": "email",
        "name": "Welcome",
        "create_datetime": "2024-01-01T10:00:00",
        "update_datetime": "2024-01-02T10:00:00",
        "content": "Hi {{ name }}",
    }
    with requests_mock.Mocker() as m:
        m.get("http://example.com/templates/u1/", json=payload)
        result = runner.invoke(app, ["--base-url", "http://example.com/", "get", "u1"])
    assert result.exit_code == 0
    out = result.stdout
    assert "UUID: u1" in out
    assert "Hi {{ name }}" in out


def test_cli_render_to_file(tmp_path):
    output_dir = tmp_path / "out"
    with requests_mock.Mocker() as m:
        m.post(
            "http://example.com/templates/u1/render/",
            text="rendered",
            headers={"Content-Disposition": "attachment; filename=msg.txt"},
        )
        result = runner.invoke(
            app,
            [
                "--base-url",
                "http://example.com/",
                "--output",
                str(output_dir),
                "render",
                "u1",
                json.dumps({"name": "A"}),
            ],
        )
    assert result.exit_code == 0
    output_file = output_dir / "msg.txt"
    assert output_file.exists()
    assert output_file.read_text(encoding="utf-8") == "rendered"


def test_cli_render_explicit_filename_not_overridden(tmp_path):
    output_file = tmp_path / "out.txt"
    with requests_mock.Mocker() as m:
        m.post(
            "http://example.com/templates/u1/render/",
            text="rendered",
            headers={"Content-Disposition": "attachment; filename=msg.txt"},
        )
        result = runner.invoke(
            app,
            [
                "--base-url",
                "http://example.com/",
                "--output",
                str(output_file),
                "render",
                "u1",
                json.dumps({"name": "A"}),
            ],
        )
    assert result.exit_code == 0
    assert output_file.exists()
    assert output_file.read_text(encoding="utf-8") == "rendered"
