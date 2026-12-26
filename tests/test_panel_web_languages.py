"""Built-in web locales work without a server-side language file."""
import ast
from html import escape, unescape
from html.parser import HTMLParser
import re
from types import SimpleNamespace
import unittest
from unittest.mock import Mock

from test_panel_managed_accounts import SOURCE, functions


def catalog_namespace(cookie=None):
    tree = ast.parse(SOURCE)
    start = next(i for i, n in enumerate(tree.body) if isinstance(n, ast.Assign)
                 and isinstance(n.targets[0], ast.Name) and n.targets[0].id == "_WEB_CATALOG")
    end = next(i for i, n in enumerate(tree.body[start:], start)
               if isinstance(n, ast.FunctionDef) and n.name == "_language_headers")
    ns = {"HTMLParser": HTMLParser, "re": re, "escape": escape, "unescape": unescape,
          "request": SimpleNamespace(cookies=cookie or {}), "Flask": lambda _: None}
    exec(compile(ast.Module(body=tree.body[start:end], type_ignores=[]), "panel.py", "exec"), ns)
    return ns


class WebLanguages(unittest.TestCase):
    def test_default_and_supported_locale(self):
        for raw,want in (({}, "pt-BR"),({"vps_web_language":"es"}, "es"),
                         ({"vps_web_language":"en"}, "en"),({"vps_web_language":"evil"}, "pt-BR")):
            ns = catalog_namespace(raw)
            self.assertEqual(ns["panel_locale"](), want)

    def test_labels_and_replacements_leave_human_data_unchanged(self):
        ns = catalog_namespace()
        source = """<a href="/Dados" title="Ações: Dados" data-copy="Dados &amp; Más">
        <strong translate="no">Dados &amp; Más</strong></a><p>Conta 'Guardar' excluída.</p>
        <script>const key='Dados';</script>"""
        html = ns["panel_html"](source, "en")
        self.assertIn('href="/Dados"', html)
        self.assertIn('title="Actions: Dados"', html)
        self.assertIn('data-copy="Dados &amp; Más"', html)
        self.assertIn('<strong translate="no">Dados &amp; Más</strong>', html)
        self.assertIn("Account 'Guardar' deleted.", html)
        self.assertIn("const key='Dados';", html)
        self.assertEqual(ns["panel_text"]("Contraseña", "pt-BR"), "Senha")
        self.assertEqual(ns["panel_text"]("Excluir conta SSH?", "es"), "¿Eliminar cuenta SSH?")

    def test_save_rejects_unknown_language_and_never_uses_a_user_redirect(self):
        resp = Mock()
        ns = functions("set_panel_language", request=SimpleNamespace(form={"lang":"xx", "next":"https://example.com"}),
                       WEB_LANGUAGES={"pt-BR":"Português", "en":"English"},
                       WEB_LANGUAGE_COOKIE="vps_web_language", app=SimpleNamespace(config={"SESSION_COOKIE_SECURE":True}),
                       session={}, Response=lambda body,status: (body,status), redirect=Mock(return_value=resp),
                       url_for=lambda target: "/"+target)
        self.assertEqual(ns["set_panel_language"]()[1], 400)
        resp.set_cookie.assert_not_called()
        ns["request"].form["lang"]="en"
        self.assertIs(ns["set_panel_language"](), resp)
        ns["redirect"].assert_called_once_with("/login",code=303)
        resp.set_cookie.assert_called_once_with("vps_web_language","en",max_age=365*86400,
                                               httponly=True,secure=True,samesite="Lax",path="/")
