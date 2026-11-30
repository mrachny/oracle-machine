FROM langchain/langgraph-api:3.12

ADD . /deps/agent-host

RUN set -ex && \
    for line in '[project]' \
                'name = "agent-host"' \
                'version = "0.1"' \
                'dependencies = ["langchain-anthropic"]' \
                '[tool.setuptools]' \
                'py-modules = ["graph"]' ; do \
        echo "$line" >> /deps/agent-host/pyproject.toml; \
    done

RUN PYTHONDONTWRITEBYTECODE=1 pip install --no-cache-dir -c /api/constraints.txt -e /deps/*

ENV LANGSERVE_GRAPHS='{"agent": "/deps/agent-host/graph.py:graph"}'
