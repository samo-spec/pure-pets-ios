from pathlib import Path
root=Path(__file__).resolve().parents[1]
ui=root/'Sources/PPChatCellUI'
t=(ui/'PPChatCellTokens.swift').read_text()
s=(ui/'PPExpandableChatCell+Summary.swift').read_text()
a=(ui/'PPChatCellSubcomponents.swift').read_text()
b=(ui/'PPExpandableChatCell+Behavior.swift').read_text()
assert 'outerVerticalInset: CGFloat = 10' in t
assert 'collapsedCornerRadius: CGFloat = 18' in t
assert 'avatarShape' in a and '.clipShape(avatarShape)' in a
assert 'Button(action: openChat)' in s and 'Button(action: toggleExpanded)' in s
assert 'PPUnreadBadge(count: effectiveUnreadCount' in s
assert 'PPChatActivityPreviewView(' in s and 'optimisticMessage: replyState.optimisticMessage' in s
assert 'timestamp' in s and 'style.minimumTouchTarget' in s
assert 'RoundedRectangle(cornerRadius: 12' in s
assert 'sendQuickReply(message, thread.id)' in b and 'onOpenChat(thread.id)' in b
print("PASS SOV11 chat presentation and action source contracts")
