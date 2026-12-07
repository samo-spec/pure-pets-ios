"""Regression checks for shared product media geometry and renderer scope."""
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
SHARED = (ROOT / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
HOME = (ROOT / "ModrenAppVC/SwiftUIHome/Views/HomeUniversalCard.swift").read_text()
MARKET = (ROOT / "ModrenAppVC/PPDataView/PPMarketplaceCompatibilityCard.swift").read_text()

class MediaCanvasTests(unittest.TestCase):
    def test_geometry_production_code(self):
        policy = SHARED.split("enum PPUniversalProductMediaGeometry {",1)[1].split("/// Shared by",1)[0]
        swift = "import Foundation\nimport CoreGraphics\n enum PPUniversalProductMediaGeometry {" + policy + r'''
let canvases = [CGSize(width: 160,height: 140), CGSize(width: 170,height: 170), CGSize(width: 140,height: 260), CGSize(width: 300,height: 180)]
let images = [CGSize(width: 100,height: 200), CGSize(width: 200,height: 100), CGSize(width: 100,height: 100), CGSize(width: 20,height: 500), CGSize(width: 500,height: 20), CGSize(width: 160,height: 140)]
var count = 0
for canvasSize in canvases {
    let canvas = CGRect(origin: CGPoint(x: 7,y: 11),size: canvasSize)
    for image in images {
        let fit = PPUniversalProductMediaGeometry.fittedRect(image:image,canvas:canvas)
        precondition(abs(fit.width / fit.height - image.width / image.height) < 0.00001)
        precondition(abs(fit.midX - canvas.midX) < 0.00001 && abs(fit.midY - canvas.midY) < 0.00001)
        precondition(fit.width <= canvas.width + 0.00001 && fit.height <= canvas.height + 0.00001)
        let a = fit.width * fit.height
        if let gaps = PPUniversalProductMediaGeometry.gaps(image:image,canvas:canvas) {
            precondition(abs(a + gaps.first.width*gaps.first.height + gaps.second.width*gaps.second.height - canvas.width*canvas.height) < 0.01)
            precondition(gaps.first.intersection(fit).isEmpty && gaps.second.intersection(fit).isEmpty)
        } else {
            precondition(abs(a - canvas.width*canvas.height) < 0.01)
        }
        count += 1
    }
}
precondition(PPUniversalProductMediaGeometry.gaps(image:.zero,canvas:CGRect(x:0,y:0,width:160,height:140)) == nil)
precondition(PPUniversalProductMediaGeometry.gaps(image:CGSize(width:20,height:20),canvas:.zero) == nil)
print("\(count) aspect-ratio cases plus 2 invalid-input cases passed")
'''
        result = subprocess.run(["xcrun","swift","-"], input=swift,text=True,capture_output=True,timeout=60)
        self.assertEqual(result.returncode,0,result.stderr)
        print(result.stdout.strip())
    def test_scope_and_shared_canvas(self):
        self.assertIn("adaptiveProductMedia: isProductImagePresentation && !isAdsMode",SHARED)
        self.assertIn("PPUniversalMirroredImageView: PPUniversalAdaptiveProductImageView",SHARED)
        self.assertIn("PPUniversalAdaptiveProductImageView()",HOME)
        self.assertIn("PPUniversalAdaptiveProductImageView()",MARKET)
        self.assertIn("showsRetryAction: true",MARKET)
    def test_bounded_reuse(self):
        self.assertIn("guard lastBounds != bounds else { return }",SHARED)
        self.assertIn("CATransaction.setDisableActions(true)",SHARED)
        self.assertIn("firstEdge.contents = nil",SHARED)
        self.assertIn("secondEdge.contents = nil",SHARED)
        self.assertIn("edge.contentsRect = sample",SHARED)
        self.assertIn("image !== adaptivePlaceholder, !image.isSymbolImage",SHARED)
        self.assertIn("coordinator.signature == requestSignature",SHARED)
    def test_service_geometry(self):
        service = SHARED.split("private struct PPUniversalServiceCard: View",1)[1].split("private enum PPUniversalServiceArtworkPlaceholder",1)[0]
        self.assertIn("serviceArtworkRepresentable(symbol: note.symbol, size: size)\n                    .frame(width: size.width, height: size.height)",service)
        self.assertIn("usesAspectFitContainment: false",service)
        self.assertNotIn("adaptiveProductMedia: true",service)

if __name__ == "__main__":
    unittest.main()
