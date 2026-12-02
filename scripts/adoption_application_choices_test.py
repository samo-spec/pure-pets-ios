from pathlib import Path
import re
import unittest
root = Path(__file__).resolve().parents[1] / 'Pure Pets'
source = (root / 'MainApp/AdoptPet/PPCommunityScreens.swift').read_text()
screen = source[source.index('struct PPAdoptionApplicationScreen: View'):source.index('private struct CommunityConfiguredQuestionField: View')]
class AdoptionApplicationChoicesTests(unittest.TestCase):
    def test_eight_choice_bindings_and_original_message(self):
        for field in ('householdType','householdMembers','children','existingPets','petExperience','housingPermission','dailyRoutine','carePlan'):
            self.assertRegex(screen, r'CommunityAdoptionChoiceField\([^\n]*answer: \$store\.'+field+r'\b')
        self.assertIn('CommunityField(title: PPAdoptLang("community_application_message"), text: $store.message)',screen)
    def test_selection_and_custom_answer_share_existing_binding(self):
        self.assertIn('answer = PPAdoptLang(key)',screen)
        self.assertIn('text: $answer',screen)
        self.assertIn('answer = ""',screen)
    def test_localization(self):
        keys = set(re.findall(r'"(community_adopt_choice_[a-z_]+)"',screen))
        self.assertGreater(len(keys),30)
        for lang in ('en','ar'):
            strings=(root/(lang+'.lproj')/'Localizable.strings').read_text()
            for key in keys:
                self.assertEqual(strings.count('"'+key+'" ='),1, key+' '+lang)
    def test_preserves_configuration_and_submission(self):
        for token in ('store.loadQuestions()', 'store.saveDraft()', 'store.submit()', 'store.complete', 'store.questionAnswers[question.id'):
            self.assertIn(token,screen)
if __name__=='__main__': unittest.main()
