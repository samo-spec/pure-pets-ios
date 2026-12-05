from pathlib import Path
root=Path(__file__).resolve().parents[1]
base=root/'Pure Pets/MainApp/GEMENI'
view=(base/'PPNovaChatViewController.m').read_text()
bubble=(base/'PPNovaMessageBubbleCell.m').read_text()
assert 'PPNovaMaximumFallbackTextItems' not in bubble
assert 'pp_puraV3PresentationText:' in view
assert 'pura_v3_emergency_guidance' in view
assert 'pp_puraV3LocalEmergency:' in view
a=view.index('- (void)pp_sendNovaCartConfirmationFollowUpForProduct:(PetAccessory *)product {')
b=view.index('- (void)addUserMessage:',a)
assert 'sendMessage:' not in view[a:b]
assert 'nova_added_to_cart' in view[a:b]
print('PURA V3 presentation and local action authority: 6 source checks passed')

assert "pp_puraV3ValidatedForm:" in view and "pp_puraV3PresentForm:" in view
assert "answers.count != fields.count" in view and "pura_preference_form" in view
assert '[type isEqualToString:@"table"]' in view
print("PASS native preference sheet and comparison row projection source checks")
