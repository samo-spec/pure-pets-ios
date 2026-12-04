from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "Pure Pets/DesignFiles/PP/PPSelectOptionViewController/PPSelectOptionViewController.m").read_text()
assert "didSelectObjectAndReturnDevID" not in source, "Option selection must not extract device tokens"
assert "PPUserTokenID" not in source, "Option selection must not read or log historical token fields"
assert "self.onSelectOption(option);" in source
assert "self.rowDescriptor.value = display;" in source
print("Option selector V2 token privacy source guard passed")
