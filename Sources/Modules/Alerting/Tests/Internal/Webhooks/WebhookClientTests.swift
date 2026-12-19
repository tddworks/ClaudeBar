import Testing
import Foundation
import Mockable
import Quotas
import DataSources
import Providers
import Monitoring
@testable import Alerting

/// One POST per send: a 2xx is sent, anything else failed with its code.
@Suite
struct WebhookClientTests {
    private let address = try! WebhookAddress("https://hooks.slack.com/services/T000/B000/XXXX")
    private let larkAddress = try! WebhookAddress("https://open.feishu.cn/open-apis/bot/v2/hook/abc")
    private let body = Data(#"{"text":"hi"}"#.utf8)

    private func answering(_ status: Int, body: Data = Data()) -> MockNetworkClient {
        let network = MockNetworkClient()
        given(network).request(.any).willReturn((body, HTTPURLResponse(
            url: address.url, statusCode: status, httpVersion: nil, headerFields: nil)!))
        return network
    }

    private func failing(_ code: Int) -> MockNetworkClient {
        let network = MockNetworkClient()
        given(network).request(.any).willThrow(NSError(domain: NSURLErrorDomain, code: code))
        return network
    }

    @Test func `should POST the body to the webhook's URL as JSON, never from a cache`() async {
        final class Seen: @unchecked Sendable { var request: URLRequest? }
        let seen = Seen()
        let network = MockNetworkClient()
        given(network).request(.any).willProduce { request in
            seen.request = request
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        _ = await WebhookClient(networkClient: network).post(body, to: address, webhook: "id1", channel: .slack)

        #expect(seen.request?.url == address.url)
        #expect(seen.request?.httpMethod == "POST")
        #expect(seen.request?.httpBody == body)
        #expect(seen.request?.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(seen.request?.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        #expect(seen.request?.timeoutInterval == 10)
    }

    @Test func `should call a 2xx sent`() async {
        #expect(await WebhookClient(networkClient: answering(204)).post(body, to: address, webhook: "id1", channel: .slack) == .sent)
    }

    @Test func `should fail with the code a webhook answered`() async {
        #expect(await WebhookClient(networkClient: answering(404)).post(body, to: address, webhook: "id1", channel: .slack)
            == .failed(.status(404)))
    }

    @Test func `should fail as redirected away when the URL sends it to another origin`() async {
        #expect(await WebhookClient(networkClient: answering(302)).post(body, to: address, webhook: "id1", channel: .slack)
            == .failed(.redirectedAway))
    }

    @Test func `should take a Slack 2xx sent without reading a code from its body`() async {
        // A Slack URL answers its own body, and a JSON URL's may carry a "code"
        // of its own meaning: only a Lark send is judged by one.
        let ownMeaning = Data(#"{"code":404}"#.utf8)
        #expect(await WebhookClient(networkClient: answering(200, body: ownMeaning))
            .post(body, to: address, webhook: "id1", channel: .slack) == .sent)
    }

    @Test func `should take a Lark 2xx with no code in the body as sent`() async {
        #expect(await WebhookClient(networkClient: answering(200))
            .post(body, to: larkAddress, webhook: "id1", channel: .lark) == .sent)
    }

    @Test func `should take a Lark 2xx whose body answers code zero as sent`() async {
        let ok = Data(#"{"code":0,"msg":"success"}"#.utf8)
        #expect(await WebhookClient(networkClient: answering(200, body: ok))
            .post(body, to: larkAddress, webhook: "id1", channel: .lark) == .sent)
    }

    @Test func `should fail with the code a Lark body answers, though HTTP said 200`() async {
        let refused = Data(#"{"code":19021,"msg":"sign match fail or timestamp is not within one hour from current time"}"#.utf8)
        #expect(await WebhookClient(networkClient: answering(200, body: refused))
            .post(body, to: larkAddress, webhook: "id1", channel: .lark) == .failed(.lark(19021)))
    }

    @Test func `should fail as timed out when no answer comes in time`() async {
        #expect(await WebhookClient(networkClient: failing(NSURLErrorTimedOut)).post(body, to: address, webhook: "id1", channel: .slack)
            == .failed(.timedOut))
    }

    @Test func `should fail as unreachable when the host can't be reached`() async {
        #expect(await WebhookClient(networkClient: failing(NSURLErrorCannotFindHost)).post(body, to: address, webhook: "id1", channel: .slack)
            == .failed(.unreachable))
    }
}
