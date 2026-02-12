from __future__ import annotations

from dataclasses import dataclass
from typing import Any
from urllib.parse import urljoin

import requests


class TemplateClientError(RuntimeError):
    def __init__(self, message: str, status_code: int | None = None) -> None:
        super().__init__(message)
        self.status_code = status_code


class TemplateNotFound(TemplateClientError):
    pass


@dataclass
class RenderResult:
    content: str
    filename: str | None = None


class TemplateClient:
    def __init__(self, base_url: str, session: requests.Session | None = None) -> None:
        if not base_url.endswith("/"):
            base_url = f"{base_url}/"
        self.base_url = base_url
        self.session = session or requests.Session()

    def list_templates(self) -> dict[str, Any]:
        url = urljoin(self.base_url, "templates/")
        page = 1
        all_items: list[dict[str, Any]] = []
        total: int | None = None
        size: int | None = None
        last_page: int | None = None

        while True:
            response = self.session.get(url, params={"page": page})
            payload = self._handle_json_response(response)
            items = payload.get("items", [])
            all_items.extend(items)

            if total is None:
                total = payload.get("total")
            if size is None:
                size = payload.get("size")
            last_page = payload.get("page", last_page)

            if total is not None and len(all_items) >= total:
                break
            if not items:
                break
            if payload.get("page") is None and total is None and size is None:
                break

            if payload.get("page") is not None:
                page = payload["page"] + 1
            else:
                page += 1

        result: dict[str, Any] = {"items": all_items}
        if total is not None:
            result["total"] = total
        if size is not None:
            result["size"] = size
        if last_page is not None:
            result["page"] = last_page
        return result

    def get_template(self, template_uuid: str) -> dict[str, Any]:
        url = urljoin(self.base_url, f"templates/{template_uuid}/")
        response = self.session.get(url)
        return self._handle_json_response(response)

    def render_template(self, template_uuid: str, data: dict[str, Any]) -> RenderResult:
        url = urljoin(self.base_url, f"templates/{template_uuid}/render/")
        response = self.session.post(url, json=data)
        if response.status_code == 404:
            raise TemplateNotFound(f"Template {template_uuid} not found", status_code=404)
        if not response.ok:
            raise TemplateClientError(
                f"Unexpected response ({response.status_code})", status_code=response.status_code
            )
        filename = _filename_from_disposition(response.headers.get("Content-Disposition"))
        return RenderResult(content=response.text, filename=filename)

    def _handle_json_response(self, response: requests.Response) -> dict[str, Any]:
        if response.status_code == 404:
            raise TemplateNotFound("Template not found", status_code=404)
        if not response.ok:
            raise TemplateClientError(
                f"Unexpected response ({response.status_code})", status_code=response.status_code
            )
        try:
            return response.json()
        except ValueError as exc:  # JSON decode error
            raise TemplateClientError("Invalid JSON response") from exc


def _filename_from_disposition(disposition: str | None) -> str | None:
    if not disposition:
        return None
    parts = [part.strip() for part in disposition.split(";")]
    for part in parts[1:]:
        if part.lower().startswith("filename="):
            value = part.split("=", 1)[1].strip().strip('"')
            return value or None
    return None
