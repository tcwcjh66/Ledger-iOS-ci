import SwiftUI
import SceneKit
import UIKit

// MARK: - v3.4 3D 小鲸鱼桌面宠物（SceneKit 程序化建模，无外部模型文件）
// 身体 / 肚皮 / 尾鳍 / 胸鳍 / 眼睛 / 腮红 / 喷水柱 全由 SCNSphere / SCNCone 组成；可拖动旋转，自动呼吸浮动。

struct Whale3DView: UIViewRepresentable {
    var level: Int = 1
    var hasCrown: Bool = false

    final class Coordinator {
        var level: Int = 0
        var hasCrown: Bool = false
        var crown: SCNNode?
        var whale: SCNNode?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = true
        view.antialiasingMode = .multisampling4X
        view.scene = Self.makeScene(level: level, hasCrown: hasCrown, coordinator: context.coordinator)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        let levelChanged = context.coordinator.level != level
        let crownChanged = context.coordinator.hasCrown != hasCrown
        guard levelChanged || crownChanged else { return }
        let saved = context.coordinator.level
        context.coordinator.level = level
        context.coordinator.hasCrown = hasCrown
        context.coordinator.crown?.isHidden = !hasCrown
        if levelChanged && saved != 0 {
            // 升级时来一个欢快的弹跳
            let targetScale = CGFloat(1.0 + min(0.25, Double(level - 1) * 0.03))
            let up = SCNAction.scale(to: 1.12, duration: 0.18)
            let down = SCNAction.scale(to: targetScale, duration: 0.25)
            context.coordinator.whale?.runAction(.sequence([up, down]))
        }
    }

    // MARK: 场景

    static func makeScene(level: Int, hasCrown: Bool, coordinator: Coordinator) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        coordinator.level = level
        coordinator.hasCrown = hasCrown

        // 相机
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 42
        cameraNode.position = SCNVector3(0, 0.45, 4.4)
        cameraNode.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(cameraNode)

        // 灯光
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .omni
        key.light?.intensity = 900
        key.light?.color = UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1)
        key.position = SCNVector3(2.4, 2.8, 3.2)
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.intensity = 600
        rim.light?.color = UIColor(red: 0.62, green: 0.85, blue: 1.0, alpha: 1)
        rim.position = SCNVector3(-2.6, 0.6, -2.0)
        scene.rootNode.addChildNode(rim)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 260
        ambient.light?.color = UIColor(red: 0.85, green: 0.93, blue: 1.0, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        // 鲸鱼根节点
        let whale = SCNNode()
        whale.name = "whale"
        coordinator.whale = whale
        let scale = CGFloat(1.0 + min(0.22, Double(level - 1) * 0.035))
        whale.scale = SCNVector3(scale, scale, scale)
        scene.rootNode.addChildNode(whale)

        let bodyMat = material(UIColor(red: 0.36, green: 0.73, blue: 1.0, alpha: 1), rough: 0.18, metal: 0.05)
        let bellyMat = material(UIColor(red: 0.94, green: 0.98, blue: 1.0, alpha: 1), rough: 0.28, metal: 0.0)
        let finMat = material(UIColor(red: 0.27, green: 0.63, blue: 0.98, alpha: 1), rough: 0.22, metal: 0.05)
        let eyeMat = material(UIColor(red: 0.07, green: 0.13, blue: 0.26, alpha: 1), rough: 0.1, metal: 0.0)
        let whiteMat = material(UIColor.white, rough: 0.1, metal: 0.0)

        // 身体
        let body = SCNNode(geometry: sphere(1.0, bodyMat))
        body.scale = SCNVector3(1.28, 0.95, 0.98)
        whale.addChildNode(body)

        // 肚皮
        let belly = SCNNode(geometry: sphere(0.78, bellyMat))
        belly.scale = SCNVector3(1.18, 0.72, 0.88)
        belly.position = SCNVector3(0.10, -0.36, 0.22)
        whale.addChildNode(belly)

        // 尾巴（根部 + 两片尾鳍）
        let tailRoot = SCNNode(geometry: sphere(0.34, finMat))
        tailRoot.scale = SCNVector3(1.0, 0.85, 0.85)
        tailRoot.position = SCNVector3(-1.22, 0.10, 0)
        whale.addChildNode(tailRoot)
        for sign in [-1.0, 1.0] {
            let fluke = SCNNode(geometry: sphere(0.36, finMat))
            fluke.scale = SCNVector3(1.05, 0.36, 0.42)
            fluke.position = SCNVector3(-1.58, 0.20, 0)
            fluke.eulerAngles = SCNVector3(0, 0, CGFloat(sign) * 0.50)
            fluke.runAction(.repeatForever(.sequence([
                .rotateBy(x: 0, y: 0, z: CGFloat(sign) * 0.16, duration: 1.4),
                .rotateBy(x: 0, y: 0, z: -CGFloat(sign) * 0.16, duration: 1.4)
            ])))
            whale.addChildNode(fluke)
        }

        // 胸鳍
        for sign in [-1.0, 1.0] {
            let fin = SCNNode(geometry: sphere(0.32, finMat))
            fin.scale = SCNVector3(0.95, 0.34, 0.5)
            fin.position = SCNVector3(0.18, -0.32, CGFloat(sign) * 0.86)
            fin.eulerAngles = SCNVector3(CGFloat(sign) * 0.55, 0, -0.28)
            fin.runAction(.repeatForever(.sequence([
                .rotateBy(x: CGFloat(sign) * 0.14, y: 0, z: 0, duration: 1.1),
                .rotateBy(x: -CGFloat(sign) * 0.14, y: 0, z: 0, duration: 1.1)
            ])))
            whale.addChildNode(fin)
        }

        // 眼睛 + 高光
        for sign in [-1.0, 1.0] {
            let eye = SCNNode(geometry: sphere(0.145, eyeMat))
            eye.position = SCNVector3(0.68, 0.26, CGFloat(sign) * 0.68)
            whale.addChildNode(eye)
            let highlight = SCNNode(geometry: sphere(0.052, whiteMat))
            highlight.position = SCNVector3(0.74, 0.33, CGFloat(sign) * 0.77)
            whale.addChildNode(highlight)
            // 腮红
            let blushMat = SCNMaterial()
            blushMat.diffuse.contents = UIColor(red: 1.0, green: 0.62, blue: 0.76, alpha: 1)
            blushMat.lightingModel = .physicallyBased
            blushMat.roughness.contents = 0.5
            let blush = SCNNode(geometry: sphere(0.10, blushMat))
            blush.scale = SCNVector3(1.2, 0.7, 0.35)
            blush.position = SCNVector3(0.80, 0.05, CGFloat(sign) * 0.63)
            whale.addChildNode(blush)
        }

        // 微笑嘴巴（细圆环）
        let mouth = SCNNode(geometry: torus(0.14, 0.025, finMat))
        mouth.scale = SCNVector3(1.1, 0.55, 1.0)
        mouth.eulerAngles = SCNVector3(CGFloat.pi / 2, 0, 0)
        mouth.position = SCNVector3(0.95, -0.02, 0)
        whale.addChildNode(mouth)

        // 喷水柱
        for (i, offset) in [(-0.14, 0.0), (0.0, 0.06), (0.14, 0.0)].enumerated() {
            let drop = SCNNode(geometry: sphere(0.11 - CGFloat(i % 2) * 0.02, whiteMat))
            drop.scale = SCNVector3(0.75, 1.25, 0.75)
            drop.position = SCNVector3(0.35 + CGFloat(offset.0), 1.18 + CGFloat(offset.1), 0)
            drop.runAction(.repeatForever(.sequence([
                .moveBy(x: 0, y: 0.14, z: 0, duration: 0.9),
                .moveBy(x: 0, y: -0.14, z: 0, duration: 0.9)
            ])))
            whale.addChildNode(drop)
        }

        // 皇冠（Lv.5+ 或解锁「皇冠」配饰）
        let crown = makeCrownNode()
        crown.position = SCNVector3(0.42, 1.02, 0)
        crown.eulerAngles = SCNVector3(0, 0, -0.16)
        crown.isHidden = !hasCrown
        whale.addChildNode(crown)
        coordinator.crown = crown

        // 呼吸浮动 + 缓慢自转
        whale.runAction(.repeatForever(.sequence([
            .moveBy(x: 0, y: 0.09, z: 0, duration: 1.4),
            .moveBy(x: 0, y: -0.09, z: 0, duration: 1.4)
        ])), forKey: "bob")
        body.runAction(.repeatForever(.sequence([
            .scale(to: 1.03, duration: 1.4),
            .scale(to: 1.0, duration: 1.4)
        ])), forKey: "breathe")
        return scene
    }

    private static func makeCrownNode() -> SCNNode {
        let gold = material(UIColor(red: 1.0, green: 0.80, blue: 0.28, alpha: 1), rough: 0.22, metal: 0.75)
        let root = SCNNode()
        let ring = SCNNode(geometry: torus(0.28, 0.07, gold))
        ring.scale = SCNVector3(1, 1, 0.5)
        root.addChildNode(ring)
        for z in [-0.20, 0.0, 0.20] {
            let tip = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.09, height: 0.24))
            tip.geometry?.firstMaterial = gold
            tip.position = SCNVector3(0, 0.18, z)
            root.addChildNode(tip)
        }
        return root
    }

    private static func sphere(_ r: CGFloat, _ mat: SCNMaterial) -> SCNSphere {
        let s = SCNSphere(radius: r)
        s.segmentCount = 64
        s.firstMaterial = mat
        return s
    }

    private static func torus(_ ringR: CGFloat, _ pipeR: CGFloat, _ mat: SCNMaterial) -> SCNTorus {
        let t = SCNTorus(ringRadius: ringR, pipeRadius: pipeR)
        t.ringSegmentCount = 64
        t.pipeSegmentCount = 24
        t.firstMaterial = mat
        return t
    }

    private static func material(_ color: UIColor, rough: CGFloat, metal: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .physicallyBased
        m.roughness.contents = rough
        m.metalness.contents = metal
        m.isDoubleSided = true
        return m
    }
}

// MARK: - 卡片外壳：渐变玻璃底 + 3D 小鲸鱼 + 等级说明

struct Whale3DCard: View {
    let level: Int
    let title: String
    let accessory: String

    private var hasCrown: Bool { level >= 5 || accessory == "👑" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("3D 小鲸鱼").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                FunPill(text: "Lv.\(level) \(title)", emoji: "🐳", index: 0)
                Spacer()
                Text("拖动可旋转").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xE9F8FF), Color(hex: 0xF4FBFF), Color(hex: 0xE7F1FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                // 气泡装饰
                Circle().fill(Color.white.opacity(0.55)).frame(width: 26, height: 26).offset(x: -130, y: -68)
                Circle().fill(Color.white.opacity(0.4)).frame(width: 14, height: 14).offset(x: 126, y: -82)
                Circle().fill(Color(hex: 0x9BE2FF).opacity(0.35)).frame(width: 34, height: 34).offset(x: 138, y: 64)
                Whale3DView(level: level, hasCrown: hasCrown)
            }
            .frame(height: 232)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.8), lineWidth: 1))
            Text(level >= 7 ? "传说中的鲸神！它已经能掀起 3D 水花啦，拖动转一圈看看皇冠和肚皮 ✨" : "每记一笔它就更圆一点：升级会解锁新配饰，Lv.5 起戴上金皇冠。拖动可以 360° 旋转查看，双指可缩放。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }
}