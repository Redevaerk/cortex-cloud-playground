ARG PYTHON_IMAGE=python:3.13-slim-trixie@sha256:70729b46c69b4f1e97c4822c1af3df53a1476cf5ddc6c087c0c10bc3a5678c2f

# ---------------------------------------------------------------------------
# Builder: Poetry lives in its own isolated venv and is used only as a tool to
# install the MCP runtime dependencies into a separate application venv.
# ---------------------------------------------------------------------------
FROM ${PYTHON_IMAGE} AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    POETRY_VERSION=2.5.1 \
    POETRY_HOME=/opt/poetry \
    VIRTUAL_ENV=/app/.venv

# Poetry tool venv
RUN python -m venv "$POETRY_HOME" \
 && "$POETRY_HOME/bin/pip" install --no-cache-dir --upgrade pip \
 && "$POETRY_HOME/bin/pip" install --no-cache-dir "poetry==$POETRY_VERSION"

# Application venv (target of `poetry install`)
RUN python -m venv --without-pip "$VIRTUAL_ENV"

WORKDIR /app
COPY pyproject.toml poetry.lock ./

RUN PATH="$VIRTUAL_ENV/bin:$PATH" "$POETRY_HOME/bin/poetry" install --only=main --no-root

# ---------------------------------------------------------------------------
# Runtime: only the application venv is shipped; Poetry and its tooling
# dependencies are not present in the final image.
# ---------------------------------------------------------------------------
FROM ${PYTHON_IMAGE} as final

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    FASTMCP_EXPERIMENTAL_ENABLE_NEW_OPENAPI_PARSER=true \
    VIRTUAL_ENV=/app/.venv \
    PATH="/app/.venv/bin:$PATH"

WORKDIR /app

# - Upgrade the Debian packages so OS-level CVEs fixed after the base image was
#   published (e.g. openssl, xz, util-linux) are patched in the final image.
# - pip is not needed at runtime (dependencies are already in /app/.venv).
#   Removing it (and the bundled ensurepip wheel) drops the outdated libraries
#   vendored inside pip (urllib3, msgpack, setuptools) from the final image.
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/* \
 && python -m pip uninstall -y pip \
 && rm -f /usr/local/lib/python3.13/ensurepip/_bundled/pip-*.whl \
 && groupadd --system mcpuser \
 && useradd --system --gid mcpuser --no-create-home --shell /usr/sbin/nologin mcpuser

COPY --from=builder --chown=mcpuser:mcpuser /app/.venv /app/.venv
COPY --chown=mcpuser:mcpuser src ./src

USER mcpuser

CMD ["python", "src/main.py"]
