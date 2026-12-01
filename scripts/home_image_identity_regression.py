from pathlib import Path
import subprocess
source=(Path(__file__).resolve().parents[1]/"Pure Pets/Shared/Components/AppRemoteImage.swift").read_text()
start=source.index("    static func cacheKey(_ url: URL, scope: String) -> String {")
end=source.index("\n    }",start)+6
production=source[start:end]
tests="""
let a = URL(string: "https://example.test/photo.jpg?token=abc")!
let b = URL(string: "https://example.test/photo.jpg?token=def")!
let key = PPImageIdentity.cacheKey(a, scope: "user:1")
precondition(key == PPImageIdentity.cacheKey(a, scope: "user:1"))
precondition(key != PPImageIdentity.cacheKey(b, scope: "user:1"))
precondition(key != PPImageIdentity.cacheKey(a, scope: "user:2"))
precondition(key != PPImageIdentity.cacheKey(a, scope: "guest"))
precondition(!key.contains("token") && !key.contains("example.test"))
print("PASS 5 executable cache identity assertions")
"""
subprocess.run(["swift","-"],input="import Foundation\nimport CryptoKit\nenum PPImageIdentity {\n"+production+"\n}\n"+tests,text=True,check=True)
