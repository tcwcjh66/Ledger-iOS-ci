import Foundation
import MultipeerConnectivity
import Combine
import UIKit

// MARK: - v3.4 附近设备账本合并（MultipeerConnectivity：同一 Wi‑Fi / 蓝牙附近直连，不经过服务器）
// 用法：两台 iPhone 都打开「合并账本」页 → 一台「发送我的账本」、一台「寻找附近账本」→ 收到后点合并。
// 仅传输明文 JSON 备份数据，由系统点对点加密链路承载；不发送任何账号或设备标识。

final class LocalMergeManager: NSObject, ObservableObject {
    static let serviceType = "ledger-merge"

    @Published var isAdvertising = false
    @Published var isBrowsing = false
    @Published var statusText = "未开始"
    @Published var peerNames: [String] = []
    @Published var receivedData: Data?
    @Published var receivedFrom: String?

    private let myPeerID = MCPeerID(displayName: "Ledger-" + String(UIDevice.current.name.prefix(12)))
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var localPayload: Data?
    private var hasSentTo: Set<String> = []

    func configure() {
        guard session == nil else { return }
        session = MCSession(peer: myPeerID, securityIdentity: nil, encryptionPreference: .required)
        session?.delegate = self
    }

    func startAdvertising(payload: Data) {
        configure()
        localPayload = payload
        stopBrowsing()
        advertiser?.stopAdvertisingPeer()
        let adv = MCNearbyServiceAdvertiser(peer: myPeerID, discoveryInfo: ["app": "Ledger"], serviceType: Self.serviceType)
        adv.delegate = self
        adv.startAdvertisingPeer()
        advertiser = adv
        isAdvertising = true
        statusText = "正在等待附近设备连接…"
    }

    func startBrowsing(payload: Data) {
        configure()
        localPayload = payload
        stopAdvertising()
        browser?.stopBrowsingForPeers()
        hasSentTo = []
        let b = MCNearbyServiceBrowser(peer: myPeerID, serviceType: Self.serviceType)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
        isBrowsing = true
        peerNames = []
        statusText = "正在寻找附近打开合并页的 Ledger…"
    }

    func stopAdvertising() {
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        isAdvertising = false
    }

    func stopBrowsing() {
        browser?.stopBrowsingForPeers()
        browser = nil
        isBrowsing = false
    }

    func stopAll() {
        stopAdvertising()
        stopBrowsing()
        session?.disconnect()
        statusText = "已停止"
    }

    func clearReceived() {
        receivedData = nil
        receivedFrom = nil
    }

    private func sendLocalPayloadIfNeeded(to peer: MCPeerID) {
        guard let session, let payload = localPayload, !hasSentTo.contains(peer.displayName) else { return }
        do {
            try session.send(payload, toPeers: [peer], with: .reliable)
            hasSentTo.insert(peer.displayName)
            DispatchQueue.main.async { [weak self] in
                self?.statusText = "已把账本发给 \(peer.displayName)，等待对方回传…"
            }
        } catch {
            DispatchQueue.main.async { [weak self] in self?.statusText = "发送失败：\(error.localizedDescription)" }
        }
    }
}

extension LocalMergeManager: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)
        DispatchQueue.main.async { [weak self] in
            self?.statusText = "\(peerID.displayName) 已连接，正在互传账本…"
        }
    }
}

extension LocalMergeManager: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard let session else { return }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 20)
        DispatchQueue.main.async { [weak self] in
            self?.peerNames.append(peerID.displayName)
            self?.statusText = "发现 \(peerID.displayName)，正在连接…"
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { [weak self] in
            self?.peerNames.removeAll { $0 == peerID.displayName }
        }
    }
}

extension LocalMergeManager: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch state {
            case .connected:
                self.statusText = "已连接 \(peerID.displayName)，正在互传账本…"
                self.sendLocalPayloadIfNeeded(to: peerID)
            case .connecting:
                self.statusText = "正在连接 \(peerID.displayName)…"
            case .notConnected:
                if self.statusText.contains(peerID.displayName) { self.statusText = "连接已断开，可以重新寻找" }
            @unknown default:
                break
            }
        }
        if state == .connected { sendLocalPayloadIfNeeded(to: peerID) }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async { [weak self] in
            self?.receivedData = data
            self?.receivedFrom = peerID.displayName
            self?.statusText = "收到来自 \(peerID.displayName) 的账本，点「合并到当前账本」即可去重合并"
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}