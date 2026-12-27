"""guard.py のテスト。python3 -m unittest discover -s scripts で動かす。"""

import copy
import unittest

import guard

BASE = {
    "projects": {
        "rss-news-site": {
            "github": {"description": "x", "required_status_checks": ["check"]},
            "cloudflare": {
                "api_tokens": {"deploy": {"account": ["D1 Write"], "zones": {"rikiyaota.kyoto": ["DNS Write"]}}},
                "r2_keys": {"app": {"bucket": "rss-news-site-data", "access": "read"}},
            },
        }
    }
}


class PolicyTest(unittest.TestCase):
    def setUp(self):
        self.new = copy.deepcopy(BASE)
        self.projects = self.new["projects"]
        self.site = self.projects["rss-news-site"]

    def ok(self):
        self.assertEqual(guard.check_policy(BASE, self.new), [])

    def ng(self, text):
        self.assertIn(text, "\n".join(guard.check_policy(BASE, self.new)))

    def test_no_change(self):
        self.ok()

    def test_add_project(self):
        self.projects["new-app"] = {"github": {"description": "x"}, "cloudflare": {}}
        self.projects["new-cli"] = {"github": {"description": "x"}}
        self.ok()

    def test_remove_project(self):
        del self.projects["rss-news-site"]
        self.ng("プロジェクトがなくなる")

    def test_unknown_permission(self):
        self.site["cloudflare"]["api_tokens"]["deploy"]["account"].append("Account API Tokens Write")
        self.ng("一覧にない権限")

    def test_unknown_zone_and_permission(self):
        zones = self.site["cloudflare"]["api_tokens"]["deploy"]["zones"]
        zones["example.com"] = ["DNS Write"]
        self.ng("一覧にないゾーン")
        del zones["example.com"]
        zones["rikiyaota.kyoto"].append("Zone Settings Write")
        self.ng("一覧にない権限")

    def test_unknown_key(self):
        self.site["cloudflare"]["tfstate_bucket_name"] = "kaidoki-tfstate"
        self.ng("知らない項目")

    def test_wrong_types(self):
        self.site["github"]["access_owner_policy"] = "yes"
        self.ng("型が違う")
        self.site["github"].pop("access_owner_policy")
        self.site["cloudflare"]["token_rotation"] = True
        self.ng("型が違う")
        self.site["cloudflare"] = None
        self.ng("型が違う")

    def test_r2_bucket(self):
        key = self.site["cloudflare"]["r2_keys"]["app"]
        for bucket in ["kaidoki-data", "rss-news-site-tfstate"]:
            key["bucket"] = bucket
            self.ng("アプリ用バケットではない")

    def test_r2_bucket_of_longer_named_project(self):
        self.projects["rss"] = {
            "github": {"description": "x"},
            "cloudflare": {"r2_keys": {"a": {"bucket": "rss-news-site-data"}}},
        }
        self.ng("別のプロジェクトのもの")

    def test_loosened(self):
        self.site["github"]["visibility"] = "private"
        self.ng("公開範囲が変わる")
        del self.site["github"]["visibility"]
        self.site["github"]["required_status_checks"] = ["other"]
        self.ng("必須の CI が減る")

    def test_visibility_default_is_public(self):
        self.site["github"]["visibility"] = "public"
        self.ok()

    def test_not_a_map(self):
        self.new = {"projects": []}
        self.ng("型が違う")


class PlanTest(unittest.TestCase):
    @staticmethod
    def check(*actions):
        return guard.check_plan({"resource_changes": [{"address": "a.b", "change": {"actions": list(actions)}}]})

    def test_safe(self):
        for action in ["no-op", "read", "create", "update"]:
            self.assertEqual(self.check(action), [])

    def test_destructive(self):
        for actions in [("delete",), ("delete", "create"), ("create", "delete"), ("forget",)]:
            self.assertTrue(self.check(*actions))

    def test_errored(self):
        self.assertTrue(guard.check_plan({"errored": True}))


if __name__ == "__main__":
    unittest.main()
