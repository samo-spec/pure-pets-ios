"""Compile and execute the production cache precedence policy using Foundation."""
from pathlib import Path
import subprocess
import tempfile
import unittest
ROOT = Path(__file__).resolve().parents[1]
D = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome"
S = (D / "Bridge/PPHomeDataBridge.m").read_text()
class Freshness(unittest.TestCase):
    def test_policy_runtime(self):
        a = S.index("static BOOL PPHomeShouldAcceptConfig(")
        b = S.index("// End HomeConfig precedence policy", a)
        policy = S[a:b]
        cases = [
            # cached, serverConfirmed, hasLocal, currentVersion, incomingVersion, expected
            (1,0,1,12,9,0), (1,0,1,12,12,0), (1,0,1,12,13,1),
            (1,0,1,12,-1,0), (1,0,1,-1,-1,0), (1,0,1,-1,1,1),
            (1,0,0,-1,-1,1), (1,1,1,12,13,0),
            (0,0,1,12,9,1), (0,1,1,12,9,0), (0,1,1,12,13,1),
            (0,1,1,12,-1,0), (0,1,1,-1,-1,1), (0,0,0,-1,-1,1),
        ]
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp)/"policy.m"
            exe = Path(tmp)/"policy"
            body = "\n".join("assert(PPHomeShouldAcceptConfig(%s) == %d);" % (",".join(map(str,x[:-1])),x[-1]) for x in cases)
            f.write_text("#import <Foundation/Foundation.h>\n#include <assert.h>\n"+policy+"\nint main(void) {\n"+body+"\nreturn 0; }")
            subprocess.run(["clang","-framework","Foundation",str(f),"-o",str(exe)],check=True)
            subprocess.run([str(exe)],check=True)
    def test_server_refresh_and_order_authority(self):
        self.assertIn("getDocumentWithSource:FIRFirestoreSourceServer",S)
        self.assertIn("PPHomeBridgeConfigVersionKey : @(incomingVersion)",S)
        self.assertIn("snapshot.metadata.hasPendingWrites",S)
        self.assertIn("[self refreshHomeConfigFromServer]",S)
        self.assertIn("publishedModulesInOrder(store.state.config.orderedSectionIDs)",(D/"Views/HomeView.swift").read_text())
        self.assertIn("if (sanitized.count == 0)",S)
if __name__ == "__main__":
    unittest.main()
