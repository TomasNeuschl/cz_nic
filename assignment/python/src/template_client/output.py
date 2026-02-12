from __future__ import annotations

import os
from pathlib import Path
from typing import TextIO


def write_output(content: str, output: str, suggested_name: str | None = None) -> Path | None:
    if output == "-":
        _write_stream(content, stream=None)
        return None

    output_path = Path(output)
    if output_path.exists() and output_path.is_dir():
        if suggested_name:
            output_path = output_path / suggested_name
        else:
            raise ValueError("Output is a directory but no filename was provided")
    elif output.endswith(os.sep):
        if suggested_name:
            output_path = output_path / suggested_name
        else:
            raise ValueError("Output is a directory but no filename was provided")
    elif suggested_name and not output_path.exists():
        # If the output path doesn't exist and has no suffix, treat it as a directory.
        if output_path.suffix:
            pass
        else:
            output_path = output_path / suggested_name

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(content, encoding="utf-8")
    return output_path


def _write_stream(content: str, stream: TextIO | None) -> None:
    if stream is None:
        print(content, end="")
        return
    stream.write(content)
