# Order-Linked Support Conversation

**Repository:** Pure Pets Users iOS  
**Feature owner:** Order Details Mission Control + canonical Support Chat  
**Status:** Source implementation applied; native verification pending  
**Date:** 2026-12-14

## Product intent

Let a customer begin a support conversation from a real order, identify the exact purchased product(s), classify the issue, and arrive in the official support chat with an editable opening message that already contains the order context.

This is an order-first workflow inspired by mature commerce support patterns. It is not a clone of another retailer's UI.

## Customer flow

1. **My Orders → Order Details**
   - The live route resolves to PPOrderDetailsMissionControlViewController.
2. **Support → Chat about this order**
   - The formal support-case and phone options remain available.
3. **Choose the subject**
   - Entire order, or one/multiple line items from the actual order.
   - Product rows use order-snapshot image, title, variant/options and quantity.
4. **Choose the issue**
   - Order question, missing item, damaged item, wrong item, delivery update, billing question, return/refund question, or other.
5. **Add an optional note**
   - The note is limited before it is carried into the chat draft.
6. **Continue to support chat**
   - The official support conversation opens.
   - The composer receives an editable message containing order reference/status, selected products, quantity, options/SKU, reason and optional note.
   - Nothing is sent automatically; the customer explicitly presses Send.

## UX decisions

- The order reference is the primary context anchor.
- “Entire order” is selected by default; choosing a product switches to item-specific scope.
- Multiple products can be selected.
- A reason is required to continue; the freeform note is optional.
- Return/refund is explicitly described as a conversation, not a formal return/refund submission. The existing “Open support case” route remains the formal path.
- The action bar stays visible above the keyboard; the content scrolls independently.
- The sheet is centered and width-limited on iPad, uses existing PP typography/surface tokens, and respects Reduce Motion.
- Product images have a fallback; item rows use stable order-line IDs.
- Arabic and English copy are supplied. Order references are displayed LTR; surrounding layout follows system RTL/LTR direction.

## Architecture and security contract

- Existing supportChatCommand action create_or_get remains the only support-thread creation/opening path.
- The canonical support thread remains customer-scoped: contextType = support, contextId = customer UID.
- Order and product data are message content only. The client does not change thread.contextType, thread.contextId, or contextSnapshot.
- The initial message is a local editable composer draft. It is not persisted or sent until the customer taps Send.
- Existing send_customer_message and all existing message authorization/validation remain authoritative.
- Existing support-case submission, call-support action, order request lifecycle, Firebase rules, Storage rules and backend functions are unchanged.
- The order context is not added to the support callable payload and does not become a new Firestore field.

## Source files changed

- PPOrderDetailsMissionControlModels.swift — new sheet route identity.
- PPOrderDetailsMissionControlSheets.swift — order/product/reason/message composer and product rows.
- PPOrderDetailsMissionControlStore.swift — order-scoped draft composition and sheet handoff.
- PPOrderDetailsMissionControlBridge.h/.m — typed bridge to support chat with an optional draft.
- ChManager.h/.m — preserve existing support lookup/thread validation and pass the optional draft after canonical thread resolution.
- PPOverlayCoordinator.h/.m — present the chat with the optional draft.
- PPMessagingScreen.swift — prefill only an empty composer on a verified support thread; never mutate support routing context.
- ar.lproj/Localizable.strings and en.lproj/Localizable.strings — bilingual labels, reasons, notices and draft copy.

No Infra source, Firebase rules, Cloud Functions, indexes or production services were changed.

## Source-level review

- git diff --check passed after the edits.
- The canonical support thread contract was re-read in the current Infra checkout.
- The new order draft is bounded and contains no payment details, delivery address or customer profile data.
- Existing chat drafts are not overwritten.
- If chat presentation fails, the existing support-unavailable alert is used.

## Native QA still required

**Xcode build/test: NOT RUN — reserved for the user under the repository's Xcode GUI + connected physical-device policy.**

Run through Xcode GUI on the currently connected physical iPhone/iPad after source review:

1. Open a single-item order and start a product-specific conversation.
2. Open a multi-item order; select one product, then multiple products, then Entire order.
3. Verify order reference, item name, options, quantity and SKU appear in the editable draft.
4. Verify the draft is not auto-sent and can be edited or cleared.
5. Verify an existing support thread is reused and its customer context remains canonical.
6. Verify missing-item, damaged-item, wrong-item, delivery, billing, return/refund and other reasons.
7. Verify formal support-case submission and phone support still work.
8. Verify no-item, unauthorized, offline, support-config failure and chat-presentation failure states.
9. Verify Arabic RTL and English LTR, VoiceOver order/labels, Dynamic Type through accessibility sizes, keyboard behavior, Reduce Motion and iPad layout.
10. Verify actual message send through the existing support-chat composer.

Do not call this production-ready until the native checks above pass.
