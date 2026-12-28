import SwiftUI
import SceneKit

extension ShifangSculpture {
    static func custom(_ name: String) async throws -> SCNGeometry {
        guard name.range(of: #"^stl-[a-f0-9-]+$"#, options: .regularExpression) != nil else { throw URLError(.fileDoesNotExist) }
        let url = ShifangAPI.origin.appending(path: "yunxiu/park/sculpture/" + name)
        let (data, _) = try await URLSession.shared.data(from: url)
        guard data.count >= 84, data.count <= 1_500_084 else { throw URLError(.cannotDecodeContentData) }
        let count = data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 80, as: UInt32.self)) }
        guard count > 0, data.count == 84 + count * 50 else { throw URLError(.cannotDecodeContentData) }
        var vertices = [SCNVector3]()
        var normals = [SCNVector3]()
        try data.withUnsafeBytes { raw in
            func point(_ offset: Int) -> SIMD3<Float> {
                SIMD3(raw.loadUnaligned(fromByteOffset: offset, as: Float.self),
                      raw.loadUnaligned(fromByteOffset: offset + 4, as: Float.self),
                      raw.loadUnaligned(fromByteOffset: offset + 8, as: Float.self))
            }
            for i in 0..<count {
                let start = 96 + i * 50
                let a = point(start), b = point(start + 12), c = point(start + 24)
                let normal = simd_cross(b - a, c - a)
                guard simd_length_squared(normal).isFinite else { throw URLError(.cannotDecodeContentData) }
                if simd_length_squared(normal) == 0 { continue }
                for position in [a,b,c] {
                    vertices.append(SCNVector3(position))
                    normals.append(SCNVector3(simd_normalize(normal)))
                }
            }
        }
        guard !vertices.isEmpty else { throw URLError(.cannotDecodeContentData) }
        let faces = SCNGeometryElement(indices: (0..<vertices.count).map(Int32.init), primitiveType: .triangles)
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals)], elements: [faces])
    }
}

struct ShifangScene: View {
    let place: ShifangPlace
    @State private var model: SCNGeometry?
    @State private var unavailable = false
    @State private var reload = 0
    @State private var reset = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RadialGradient(colors: [Color(red: 0.31, green: 0.36, blue: 0.29), Color(red: 0.055, green: 0.155, blue: 0.15)],
                           center: .center, startRadius: 3, endRadius: 230)
            if let model {
                ShifangDisplay(geometry: model)
                    .id(reset)
                    .accessibilityLabel(place.name)
                    .accessibilityHint(L10n.text("拖动旋转，双指缩放"))
                Button { reset += 1 } label: {
                    Label(L10n.text("还原视角"), systemImage: "arrow.counterclockwise")
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                        .shifangGlass(in:Circle())
                }.padding(12)
            } else if unavailable {
                Button(L10n.text("重新载入造像")) { reload += 1 }
                    .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: "\(place.model)-\(reload)") {
            unavailable = false
            model = nil
            let identifier = place.model
            do {
                let geometry: SCNGeometry
                if let bundled = await Task.detached(priority: .userInitiated, operation: { ShifangSculpture.mesh(identifier) }).value {
                    geometry = bundled
                } else { geometry = try await ShifangSculpture.custom(identifier) }
                if !Task.isCancelled { withAnimation(reduceMotion ? nil : AppMotion.reveal) { model = geometry } }
            } catch { if !Task.isCancelled { unavailable = true } }
        }
    }
}

struct ShifangDisplay: UIViewRepresentable {
    let geometry: SCNGeometry
    var back = false
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = SCNScene()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = !UIAccessibility.isReduceMotionEnabled
        view.defaultCameraController.minimumVerticalAngle = -28
        view.defaultCameraController.maximumVerticalAngle = 55
        guard let root = view.scene?.rootNode else { return view }
        let sculpture = SCNNode(geometry: geometry)
        let (lower, upper) = sculpture.boundingBox
        let size = max(upper.y - lower.y, upper.x - lower.x, upper.z - lower.z, 0.001)
        sculpture.pivot = SCNMatrix4MakeTranslation((lower.x + upper.x) / 2, (lower.y + upper.y) / 2, (lower.z + upper.z) / 2)
        sculpture.scale = SCNVector3(1 / size, 1 / size, 1 / size)
        let material = SCNMaterial()
        material.diffuse.contents = geometry.sources(for: .color).isEmpty ? UIColor(red: 0.9, green: 0.68, blue: 0.37, alpha: 1) : UIColor.white
        material.lightingModel = .blinn
        material.isDoubleSided = true
        material.shininess = 0.42
        material.specular.contents = UIColor(white: 0.32, alpha: 1)
        geometry.materials = [material]
        root.addChildNode(sculpture)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 39
        camera.camera?.zNear = 0.03
        camera.position = SCNVector3(0, 0, back ? -1.72 : 1.72)
        camera.look(at: SCNVector3Zero)
        root.addChildNode(camera)
        view.pointOfView = camera
        view.defaultCameraController.target = SCNVector3Zero
        func light(_ type: SCNLight.LightType, at point: SCNVector3, strength: CGFloat, color: UIColor) {
            let lamp = SCNNode()
            lamp.light = SCNLight()
            lamp.light?.type = type
            lamp.light?.intensity = strength
            lamp.light?.color = color
            lamp.position = point
            lamp.look(at: SCNVector3Zero)
            root.addChildNode(lamp)
        }
        light(.ambient, at: SCNVector3(0,1,0.1), strength: 275, color: .white)
        light(.directional, at: SCNVector3(-2,2,3), strength: 950, color: .white)
        light(.directional, at: SCNVector3(1.2,1,-2), strength: 790, color: UIColor(red: 1, green: 0.82, blue: 0.6, alpha: 1))
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) {}
}
