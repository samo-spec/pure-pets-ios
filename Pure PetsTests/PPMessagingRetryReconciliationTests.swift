import XCTest
@testable import Pure_Pets

@MainActor
final class PPMessagingRetryReconciliationTests: XCTestCase {
    private let currentUserID = "current-user"
    private let peerUserID = "peer-user"

    private func serverPayload(
        id: String,
        kind: String,
        type: Int,
        status: Int,
        isLocalPending: Bool
    ) -> [String: Any] {
        [
            "id": id,
            "senderID": currentUserID,
            "receiverID": peerUserID,
            "text": "",
            "type": type,
            "status": status,
            "kind": kind,
            "timestamp": Date(),
            "isLocalPending": isLocalPending,
            "isOutgoing": true,
            "fileURL": "https://example.invalid/media/\(id).jpg",
            "stickerStoragePath": kind == "sticker" ? "stickers/\(id).webp" : ""
        ]
    }

    func testConfirmedImageEchoClearsFailureWithoutAwaitingSnapshotMarker() {
        let state = PPMessagingScreenState()
        let messageID = "image-message-1"
        state.setFailure(messageID: messageID, message: "send failed")

        state.apply(
            payloads: [serverPayload(id: messageID, kind: "image", type: 1, status: 1, isLocalPending: false)],
            currentUserID: currentUserID,
            initialLoadCompleted: true,
            canLoadOlder: false,
            animated: false
        )

        XCTAssertNil(state.message(withID: messageID)?.failureText)
        XCTAssertTrue(state.isServerConfirmedOutgoingMessage(messageID: messageID))
    }

    func testConfirmedStickerEchoClearsFailureWithoutAwaitingSnapshotMarker() {
        let state = PPMessagingScreenState()
        let messageID = "sticker-message-1"
        state.setFailure(messageID: messageID, message: "send failed")

        state.apply(
            payloads: [serverPayload(id: messageID, kind: "sticker", type: 10, status: 1, isLocalPending: false)],
            currentUserID: currentUserID,
            initialLoadCompleted: true,
            canLoadOlder: false,
            animated: false
        )

        XCTAssertNil(state.message(withID: messageID)?.failureText)
        XCTAssertTrue(state.isServerConfirmedOutgoingMessage(messageID: messageID))
    }

    func testConfirmedVideoAndAudioEchoesClearFailures() {
        for (messageID, kind, type) in [
            ("video-message-1", "video", 2),
            ("audio-message-1", "audio", 3)
        ] {
            let state = PPMessagingScreenState()
            state.setFailure(messageID: messageID, message: "send failed")

            state.apply(
                payloads: [serverPayload(id: messageID, kind: kind, type: type, status: 1, isLocalPending: false)],
                currentUserID: currentUserID,
                initialLoadCompleted: true,
                canLoadOlder: false,
                animated: false
            )

            XCTAssertNil(state.message(withID: messageID)?.failureText, "\(kind) confirmation must clear its optimistic failure")
            XCTAssertTrue(state.isServerConfirmedOutgoingMessage(messageID: messageID))
        }
    }

    func testUnconfirmedOutgoingMessageKeepsFailureVisible() {
        let state = PPMessagingScreenState()
        let messageID = "pending-message-1"
        state.setFailure(messageID: messageID, message: "send failed")

        state.apply(
            payloads: [serverPayload(id: messageID, kind: "image", type: 1, status: 0, isLocalPending: true)],
            currentUserID: currentUserID,
            initialLoadCompleted: true,
            canLoadOlder: false,
            animated: false
        )

        XCTAssertEqual(state.message(withID: messageID)?.failureText, "send failed")
        XCTAssertFalse(state.isServerConfirmedOutgoingMessage(messageID: messageID))
    }

    func testLateTransportFailureCannotReintroduceFailureAfterConfirmation() {
        let state = PPMessagingScreenState()
        let messageID = "confirmed-message-1"

        state.apply(
            payloads: [serverPayload(id: messageID, kind: "sticker", type: 10, status: 1, isLocalPending: false)],
            currentUserID: currentUserID,
            initialLoadCompleted: true,
            canLoadOlder: false,
            animated: false
        )
        state.setFailure(messageID: messageID, message: "late transport failure")

        XCTAssertNil(state.message(withID: messageID)?.failureText)
    }
}

@MainActor
final class PPMessagingAdoptionContextTests: XCTestCase {
    private func header(for state: PPMessagingScreenState) -> PPMessagingHeader {
        PPMessagingHeader(state: state, relay: PPMessagingActionRelay(), onExpansionChanged: { _ in })
    }

    func testReopenedReviewUsesApplicationIDAndLocalizedCopyWithoutPrivateSnapshot() {
        let thread = ChatThreadModel(dictionary: [
            "contextType": "adoption_application",
            "contextId": "listing_applicant",
            "listingId": "listing",
            "contextSnapshot": ["title": "private answer", "detail": "private response"]
        ])
        thread.id = "applicant_owner"
        let state = PPMessagingScreenState()
        state.configure(thread: thread, isModal: false)

        guard case .listing(let review)? = header(for: state).headerContext else {
            return XCTFail("The protected conversation must have a review action in the header.")
        }
        XCTAssertEqual(review.id, "listing_applicant")
        XCTAssertEqual(review.eyebrow, PPAdoptLang("community_adoption_title"))
        XCTAssertEqual(review.title, PPAdoptLang("community_application_review_title"))
        XCTAssertEqual(review.actionTitle, PPAdoptLang("community_application_open_details"))
        XCTAssertEqual(review.detail, PPAdoptLang("community_application_protected_review_note"))
        XCTAssertNil(review.thumbnailURL)
        XCTAssertEqual(state.contextSnapshot.count, 0)
    }

    func testSupportLaunchIsConsumedOnceAndKeepsCanonicalCustomerContext() {
        let thread = ChatThreadModel(dictionary: [
            "supportThread": true,
            "supportUserId": ChatThreadModel.purePetsOfficialSupportUserID(),
            "contextType": "support",
            "contextId": "customer"
        ])
        thread.id = "customer_support"
        thread.launchAdoptionApplicationID = "listing_customer"
        let state = PPMessagingScreenState()
        state.configure(thread: thread, isModal: true)
        XCTAssertTrue(state.isSupportThread)
        XCTAssertEqual(header(for: state).headerContext?.backendID, "listing_customer")
        XCTAssertEqual(thread.contextType, "support")
        XCTAssertEqual(thread.contextId, "customer")
        XCTAssertNil(thread.launchAdoptionApplicationID)

        state.configure(thread: thread, isModal: true)
        XCTAssertNil(state.adoptionApplicationID)
        guard case .support(let support)? = header(for: state).headerContext else {
            return XCTFail("Opening general support must restore its own context.")
        }
        XCTAssertEqual(support.id, thread.id)
    }

    func testInvalidReviewCannotOpenAListingOrAnUnrelatedDocument() {
        let state = PPMessagingScreenState()
        for id in ["", " ", ".", "..", "a/b", "__reserved__", "thread", String(repeating: "a", count: 201)] {
            let thread = ChatThreadModel(dictionary: [
                "context_type": "adoption_application", "context_id": id, "listingId": "other-listing"
            ])
            thread.id = "thread"
            state.configure(thread: thread, isModal: false)
            XCTAssertTrue(state.isAdoptionReview)
            XCTAssertNil(header(for: state).headerContext)
        }
    }

    func testReconfiguringWithPetAdDropsReviewForSameParticipants() {
        let thread = ChatThreadModel(dictionary: [
            "contextType": "adoption_application", "contextId": "listing_applicant"
        ])
        thread.id = "applicant_owner"
        let state = PPMessagingScreenState()
        state.configure(thread: thread, isModal: false)
        XCTAssertEqual(state.adoptionApplicationID, "listing_applicant")
        thread.contextType = "pet_ad"
        thread.contextId = "current-ad"
        state.configure(thread: thread, isModal: false)
        XCTAssertNil(state.adoptionApplicationID)
        XCTAssertEqual(header(for: state).headerContext?.backendID, "current-ad")
    }
}
