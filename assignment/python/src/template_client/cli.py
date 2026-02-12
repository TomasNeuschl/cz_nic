from __future__ import annotations

import json
from typing import Any

import typer

from .api import RenderResult, TemplateClient, TemplateClientError, TemplateNotFound
from .output import write_output
app = typer.Typer(add_completion=False, no_args_is_help=True)


def _handle_error(exc: Exception) -> None:
    typer.echo(str(exc), err=True)
    raise typer.Exit(code=2)


def _client(base_url: str) -> TemplateClient:
    return TemplateClient(base_url=base_url)


@app.callback()
def _configure(
    ctx: typer.Context,
    base_url: str = typer.Option(
        "http://localhost/",
        "--base-url",
        help="Set a base URL for a REST server. Default is http://localhost/.",
    ),
    output: str = typer.Option(
        "-",
        "--output",
        help="Set the file where to store the output. Default is -, i.e. the stdout.",
    ),
) -> None:
    ctx.obj = {"base_url": base_url, "output": output}


@app.command("list")
def list_templates(ctx: typer.Context) -> None:
    client = _client(ctx.obj["base_url"])
    try:
        payload = client.list_templates()
        content = format_list(payload)
        write_output(content, ctx.obj["output"])
    except (TemplateNotFound, TemplateClientError, ValueError) as exc:
        _handle_error(exc)


@app.command("get")
def get_template(
    ctx: typer.Context,
    uuid: str = typer.Argument(..., help="Template UUID"),
) -> None:
    client = _client(ctx.obj["base_url"])
    try:
        payload = client.get_template(uuid)
        content = format_template(payload)
        write_output(content, ctx.obj["output"])
    except (TemplateNotFound, TemplateClientError, ValueError) as exc:
        _handle_error(exc)


@app.command("render")
def render_template(
    ctx: typer.Context,
    uuid: str = typer.Argument(..., help="Template UUID"),
    content_data: str = typer.Argument(..., help="JSON data for template placeholders"),
) -> None:
    client = _client(ctx.obj["base_url"])
    try:
        data = parse_json(content_data)
        render_result = client.render_template(uuid, data)
        write_render_output(render_result, ctx.obj["output"])
    except (TemplateNotFound, TemplateClientError, ValueError) as exc:
        _handle_error(exc)


def parse_json(value: str) -> dict[str, Any]:
    try:
        data = json.loads(value)
    except json.JSONDecodeError as exc:
        raise ValueError("CONTENT-DATA must be valid JSON") from exc
    if not isinstance(data, dict):
        raise ValueError("CONTENT-DATA must be a JSON object")
    return data


def format_list(payload: dict[str, Any]) -> str:
    items = payload.get("items", [])
    lines = []
    for item in items:
        uuid = item.get("uuid", "")
        template_type = item.get("type", "")
        name = item.get("name", "")
        created = item.get("create_datetime", "")
        updated = item.get("update_datetime", "")
        lines.append(f"{uuid} | {template_type} | {name} | {created} | {updated}")
    if not lines:
        return "(no templates)\n"
    return "\n".join(lines) + "\n"


def format_template(payload: dict[str, Any]) -> str:
    meta_lines = [
        f"UUID: {payload.get('uuid', '')}",
        f"Name: {payload.get('name', '')}",
        f"Type: {payload.get('type', '')}",
        f"Created: {payload.get('create_datetime', '')}",
        f"Updated: {payload.get('update_datetime', '')}",
    ]
    content = payload.get("content", "")
    return "\n".join(meta_lines) + "\n\n" + content + "\n"


def write_render_output(render_result: RenderResult, output: str) -> None:
    write_output(render_result.content, output, suggested_name=render_result.filename)


def main() -> None:
    app()


if __name__ == "__main__":
    main()
