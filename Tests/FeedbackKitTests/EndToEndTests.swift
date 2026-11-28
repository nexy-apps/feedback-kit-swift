import Foundation
import Testing
@testable import FeedbackKit

/// 本物の中継（か、手元で動かした中継）に実際に送る試し。
/// FEEDBACK_KIT_E2E_ENDPOINT に中継の URL（例 http://localhost:8787）を入れたときだけ動く。
/// FEEDBACK_KIT_E2E_APP_ID でアプリの ID を変えられる（ないときは app.nexy.Pinshelf）
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FEEDBACK_KIT_E2E_ENDPOINT"] != nil))
struct EndToEndTests {
    @Test func 中継に送って受け付けられる() async throws {
        let environment = ProcessInfo.processInfo.environment
        let endpoint = try #require(URL(string: environment["FEEDBACK_KIT_E2E_ENDPOINT"] ?? ""))
        let appID = environment["FEEDBACK_KIT_E2E_APP_ID"] ?? "app.nexy.Pinshelf"

        var draft = ValidationTests.filledBug()
        draft.title = "[試し] 部品からの送信"
        let payload = ReportBuilder.payload(
            draft: draft,
            appID: appID,
            context: ReportBuilder.context(for: .bug, system: .current(), settings: PayloadTests.settings),
            clientID: ClientIDStore(defaults: ClientIDStoreTests.makeDefaults()).clientID()
        )
        let image = try ImageProcessor.makeJPEG(from: ImageTests.makeJPEGWithGPS(width: 1_200, height: 800))

        let result = await FeedbackClient().submit(endpoint: endpoint, payload: payload, images: [image])
        let accepted = try result.get()
        print("受け付けられた：\(accepted)")
        #expect(accepted.reportId != nil)
    }
}
