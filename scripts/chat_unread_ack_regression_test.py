from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MANAGER = (ROOT / "Pure Pets/MainApp/NewChats/ChManager.m").read_text()


def method_body(source: str, signature: str, next_signature: str) -> str:
    start = source.index(signature)
    end = source.index(next_signature, start)
    return source[start:end]


class ChatUnreadAcknowledgementRegression(unittest.TestCase):
    def test_successful_read_ack_always_publishes_unread_refresh(self):
        body = method_body(
            MANAGER,
            "- (void)markMessagesAsReadInThread:",
            "- (void)sendImageMessage:",
        )
        self.assertIn("if (error)", body)
        self.assertIn("removeObjectForKey:threadID", body)
        self.assertIn('postNotificationName:@"UnreadCountsUpdated"', body)
        self.assertNotRegex(
            body,
            r"if\s*\(changed\)\s*\{[^}]*postNotificationName",
            "The refresh event must not depend on the in-memory unread cache containing the thread.",
        )

    def test_read_ack_does_not_clear_unread_state_on_server_error(self):
        body = method_body(
            MANAGER,
            "- (void)markMessagesAsReadInThread:",
            "- (void)sendImageMessage:",
        )
        error_branch = re.search(r"if\s*\(error\)\s*\{([\s\S]*?)\n\s*\}", body)
        self.assertIsNotNone(error_branch)
        self.assertNotIn("removeObjectForKey:threadID", error_branch.group(1))


if __name__ == "__main__":
    unittest.main()
