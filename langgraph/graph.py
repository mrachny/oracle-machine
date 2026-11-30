"""Minimal real agent: a Claude-backed ReAct loop with one example tool.

Swap in more tools / a different model as your real workflows take shape —
this is a working starting point, not a toy.
"""

import os
from datetime import datetime, timezone

from langchain_anthropic import ChatAnthropic
from langchain_core.tools import tool
from langgraph.prebuilt import create_react_agent


@tool
def current_time() -> str:
    """Return the current UTC time in ISO 8601 format."""
    return datetime.now(timezone.utc).isoformat()


model = ChatAnthropic(
    model="claude-sonnet-5-5",
    api_key=os.environ["ANTHROPIC_API_KEY"],
)

graph = create_react_agent(model, tools=[current_time])
