import requests_mock

from template_client.api import TemplateClient, TemplateNotFound


def test_list_templates():
    client = TemplateClient("http://example.com/")
    payload = {"items": [{"uuid": "u1", "name": "N"}]}
    with requests_mock.Mocker() as m:
        m.get("http://example.com/templates/", json=payload)
        assert client.list_templates() == payload


def test_get_template():
    client = TemplateClient("http://example.com/")
    payload = {"uuid": "u1", "name": "N", "content": "hi"}
    with requests_mock.Mocker() as m:
        m.get("http://example.com/templates/u1/", json=payload)
        assert client.get_template("u1") == payload


def test_list_templates_pagination():
    client = TemplateClient("http://example.com/")
    page1 = {
        "items": [{"uuid": "u1", "name": "N1"}],
        "total": 2,
        "page": 1,
        "size": 1,
    }
    page2 = {
        "items": [{"uuid": "u2", "name": "N2"}],
        "total": 2,
        "page": 2,
        "size": 1,
    }
    with requests_mock.Mocker() as m:
        m.get(
            "http://example.com/templates/",
            response_list=[{"json": page1}, {"json": page2}],
        )

        result = client.list_templates()

    assert result["items"] == page1["items"] + page2["items"]
    assert result["total"] == 2


def test_render_template_with_filename():
    client = TemplateClient("http://example.com/")
    with requests_mock.Mocker() as m:
        m.post(
            "http://example.com/templates/u1/render/",
            text="rendered",
            headers={"Content-Disposition": "attachment; filename=msg.txt"},
        )
        result = client.render_template("u1", {"name": "A"})
        assert result.content == "rendered"
        assert result.filename == "msg.txt"


def test_get_template_404():
    client = TemplateClient("http://example.com/")
    with requests_mock.Mocker() as m:
        m.get("http://example.com/templates/u1/", status_code=404)
        try:
            client.get_template("u1")
        except TemplateNotFound as exc:
            assert exc.status_code == 404
        else:
            raise AssertionError("Expected TemplateNotFound")
