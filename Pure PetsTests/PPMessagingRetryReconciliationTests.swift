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
