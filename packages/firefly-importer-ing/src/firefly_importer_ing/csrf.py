"""Protection against cross-site request forgery.

Every session gets a random token, which the templates put into each form
as the hidden field `csrf_token` (`csrf_token()` in Jinja). A request that
changes something (POST, PUT, PATCH, DELETE) has to send that token back;
another site can't read it, so it can't forge such a request. The session
cookie is signed, so the token in it can't be set from outside either.

The token lives as long as the session: a page may stay open for hours
before its form is sent. Signing in or out clears the session and with it
the token, so forms of pages opened before then are refused.

`CSRF_ENABLED = False` turns the check off (for tests).
"""

from __future__ import annotations

import hmac
import secrets

from flask import Flask, current_app, request, session

FIELD = "csrf_token"
SESSION_KEY = "csrf_token"
CHECKED_METHODS = frozenset({"POST", "PUT", "PATCH", "DELETE"})


class CSRFError(Exception):
    """A request that changes something came without the session's token."""


def token() -> str:
    """The token of the current session, created on first use."""
    if SESSION_KEY not in session:
        session[SESSION_KEY] = secrets.token_urlsafe(32)
    return session[SESSION_KEY]


def init_app(app: Flask) -> None:
    app.config.setdefault("CSRF_ENABLED", True)
    app.jinja_env.globals["csrf_token"] = token
    app.before_request(_check)


def _check() -> None:
    if not current_app.config["CSRF_ENABLED"]:
        return
    if request.method not in CHECKED_METHODS:
        return
    expected = session.get(SESSION_KEY)
    sent = request.form.get(FIELD, "")
    # Compared as bytes: `compare_digest` refuses strings that aren't ASCII
    if not expected or not hmac.compare_digest(
        sent.encode(), expected.encode()
    ):
        raise CSRFError
