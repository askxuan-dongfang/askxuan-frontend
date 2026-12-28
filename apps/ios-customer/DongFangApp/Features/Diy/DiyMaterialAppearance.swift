import SwiftUI
import SceneKit
import simd

// The JSON and source images are shared byte-for-byte with H5. UIKit thumbnails
// and SceneKit consume the same cropped, color-calibrated reference surface.
struct DiyAppearanceProfile: Decodable {
    let roughness, clearcoat, metalness, transmission, ior, normalStrength, contrast: Double
    let tint: Bool
    let source: String
    let crop: [Double]
    var brightness: Double?
}

@MainActor enum DiyMaterialAppearance {
    private struct Catalog: Decodable {
        let profiles: [String: DiyAppearanceProfile]
        let byMaterialId, byTexture, byType: [String: String]
    }
    static var root: URL? { Bundle.main.url(forResource: "DiyMaterials", withExtension: nil) }
    private static let catalog: Catalog? = {
        guard let url = root?.appendingPathComponent("appearance.json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Catalog.self, from: data)
    }()
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>(); cache.countLimit = 96; cache.totalCostLimit = 24 * 1024 * 1024; return cache
    }()
    static func profile(id: Int64, texture: String?, type: String?, finish: String?) -> (String, DiyAppearanceProfile)? {
        guard let catalog else { return nil }
        var key = catalog.byMaterialId[String(id)] ?? catalog.byTexture[texture ?? ""] ?? catalog.byType[type ?? ""] ?? "fallback"
        if key == "wood", finish == "natural" { key = "wood-natural" }
        return catalog.profiles[key].map { (key, $0) }
    }
    static func profile(_ bead: DiyBeadSlot) -> (String, DiyAppearanceProfile)? {
        profile(id: bead.materialId, texture: bead.textureKey, type: bead.materialType, finish: bead.finish)
    }
    static func image(id: Int64, texture: String?, type: String?, finish: String?, color: String?, channel: String = "color") -> UIImage? {
        guard let (key, profile) = profile(id: id, texture: texture, type: type, finish: finish), let root else { return nil }
        let name = channel == "color" ? profile.source : key.hasPrefix("wood") ? (channel == "normal" ? "rosewood-nor_gl.jpg" : "rosewood-Rough.jpg") : ""
        if name.isEmpty {
            return channel == "color" ? fallbackImage(color: color, texture: texture, type: type) : nil
        }
        let cacheKey = "\(key):\(channel):\(color ?? "")" as NSString
        if let cached = images.object(forKey: cacheKey) { return cached }
        guard let source = UIImage(contentsOfFile: root.appendingPathComponent(name).path)?.cgImage else { return nil }
        let crop = profile.crop
        guard crop.count == 4, let patch = source.cropping(to: CGRect(x: Double(source.width) * crop[0], y: Double(source.height) * crop[1], width: Double(source.width) * crop[2], height: Double(source.height) * crop[3])),
              let context = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 256 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.interpolationQuality = .high; context.draw(patch, in: CGRect(x: 0, y: 0, width: 256, height: 256))
        if channel == "color", profile.tint {
            let value = UInt32((color ?? "93795B").replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0x93795B
            let rgb = [Double((value >> 16) & 255), Double((value >> 8) & 255), Double(value & 255)]
            var mean = 0.0
            for i in stride(from: 0, to: 256 * 256 * 4, by: 4) { mean += (Double(bytes[i]) * 0.2126 + Double(bytes[i+1]) * 0.7152 + Double(bytes[i+2]) * 0.0722) / (256 * 256) }
            for i in stride(from: 0, to: 256 * 256 * 4, by: 4) {
                let light = Double(bytes[i]) * 0.2126 + Double(bytes[i+1]) * 0.7152 + Double(bytes[i+2]) * 0.0722
                let modulation = max(0.4, min(1.45, 1 + profile.contrast * (light / max(1, mean) - 1))) * (profile.brightness ?? 1)
                for c in 0..<3 { bytes[i+c] = UInt8(max(0, min(255, (rgb[c] * modulation).rounded()))) }
            }
        }
        guard let output = context.makeImage() else { return nil }
        let image = UIImage(cgImage: output); images.setObject(image, forKey: cacheKey, cost: 256 * 256 * 4); return image
    }
    static func image(_ bead: DiyBeadSlot, channel: String = "color") -> UIImage? {
        image(id: bead.materialId, texture: bead.textureKey, type: bead.materialType, finish: bead.finish, color: bead.colorHex, channel: channel)
    }
    static func fallbackImage(color: String?, texture: String?, type: String?) -> UIImage? {
        let key = "fallback:\(color ?? ""):\(texture ?? ""):\(type ?? "")" as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let context = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 128 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let value = UInt32((color ?? "93795B").replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0x93795B
        let rgb = [Double((value >> 16) & 255), Double((value >> 8) & 255), Double(value & 255)]
        let kind = (texture ?? "") + " " + (type ?? "")
        func random(_ x: Double, _ y: Double) -> Double { let n = sin(x * 127.1 + y * 311.7) * 43758.5453; return n - floor(n) }
        func noise(_ x: Double, _ y: Double) -> Double {
            let ix = floor(x), iy = floor(y), fx = x - ix, fy = y - iy
            let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
            return (random(ix,iy) * (1-u) + random(ix+1,iy) * u) * (1-v) + (random(ix,iy+1) * (1-u) + random(ix+1,iy+1) * u) * v
        }
        for y in 0..<128 { for x in 0..<128 {
            let dx = Double(x), dy = Double(y), cloud = noise(dx/28,dy/28)*0.55 + noise(dx/12,dy/12)*0.3 + noise(dx/4,dy/4)*0.15
            let grain = noise(dx/2.5+cloud*1.4,dy/55), speck = random(dx,dy)
            var light = 0.91 + cloud * 0.18
            if kind.contains("wood") { light = 0.79 + grain*0.28 + speck*0.025 }
            else if kind.contains("seed") || kind.contains("bodhi") { light = 0.88 + cloud*0.17 - (speck > 0.995 ? 0.3 : 0) }
            else if ["agate","amber","tiger"].contains(where: kind.contains) { light = 0.83 + cloud*0.32 + noise(dx/40,dy/8)*0.08 }
            else if ["lapis","turquoise"].contains(where: kind.contains) { light = 0.78 + cloud*0.38 + (speck > 0.997 ? 0.4 : 0) }
            else if ["crystal","jade","glass"].contains(where: kind.contains) { light = 0.92 + cloud*0.16 }
            let i = (y * 128 + x) * 4
            for c in 0..<3 { pixels[i+c] = UInt8(max(0,min(255,(rgb[c] * light).rounded()))) }; pixels[i+3] = 255
        } }
        guard let output = context.makeImage() else { return nil }; let image = UIImage(cgImage: output)
        images.setObject(image, forKey: key, cost: 128*128*4); return image
    }
    static func apply(_ bead: DiyBeadSlot, to material: SCNMaterial) {
        guard let (_, profile) = profile(bead) else { return }
        material.metalness.contents = profile.metalness
        material.roughness.contents = profile.metalness > 0.5 && bead.finish == "brushed" ? max(0.4, profile.roughness) : profile.roughness
        material.clearCoat.contents = profile.clearcoat
        material.clearCoatRoughness.contents = max(0.18, profile.roughness)
        material.normal.intensity = profile.normalStrength
        for (channel, property) in [("color", material.diffuse), ("normal", material.normal), ("roughness", material.roughness)] {
            if let image = image(bead, channel: channel) {
                property.contents = image; property.wrapS = .mirror
                property.contentsTransform = SCNMatrix4MakeScale(2, 1, 1)
                if channel == "roughness" { property.intensity = profile.roughness }
            }
        }
        // SceneKit has no volume-transmission property. Keep reflected lighting
        // and use two transparent surfaces with angle-dependent optical density;
        // this is a native approximation, not a claim of volumetric refraction.
        let transmission = profile.transmission > 0 ? max(0, min(1, bead.translucency ?? profile.transmission)) : 0
        if transmission > 0.1 {
            material.transparencyMode = .dualLayer
            material.fresnelExponent = 5
            material.setValue(NSNumber(value: transmission), forKey: "diyTransmission")
            material.shaderModifiers = [.surface: """
                uniform float diyTransmission;
                #pragma transparent
                #pragma body
                float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
                float fresnel = pow(1.0 - facing, 5.0);
                float density = 1.0 - diyTransmission * 0.72 * (1.0 - fresnel);
                _surface.diffuse.a *= density;
                """]
        }
    }
    private struct Mesh: Decodable {
        let positions, normals, uv: [Float]
        let indices: [Int32]
    }
    private static var accessoryMeshes: [String: SCNGeometry] = [:]
    static func accessoryGeometry(_ kind: String, mounted: Bool = false) -> SCNGeometry? {
        let cacheKey = mounted ? kind + ".mounted" : kind
        if let cached = accessoryMeshes[cacheKey] { return cached.copy() as? SCNGeometry }
        guard let profile = DiyGeometry.profile(kind), let url = root?.appendingPathComponent(profile.file),
              let data = try? Data(contentsOf: url), let mesh = try? JSONDecoder().decode(Mesh.self, from: data),
              mesh.positions.count % 3 == 0, mesh.normals.count == mesh.positions.count, mesh.uv.count == mesh.positions.count / 3 * 2 else { return nil }
        var positions = mesh.positions
        var vectors = mesh.normals
        let fitted = mounted && DiyStockEye.fit(positions: &positions, normals: &vectors, indices: mesh.indices)
        let vertices = stride(from: 0, to: positions.count, by: 3).map { SCNVector3(positions[$0], positions[$0+1], positions[$0+2]) }
        let normals = stride(from: 0, to: vectors.count, by: 3).map { SCNVector3(vectors[$0], vectors[$0+1], vectors[$0+2]) }
        let uv = stride(from: 0, to: mesh.uv.count, by: 2).map { CGPoint(x: CGFloat(mesh.uv[$0]), y: CGFloat(mesh.uv[$0+1])) }
        let elements: [SCNGeometryElement] = fitted
            ? [.init(indices: Array(mesh.indices.dropFirst(DiyStockEye.indexCount)), primitiveType: .triangles),
               .init(indices: Array(mesh.indices.prefix(DiyStockEye.indexCount)), primitiveType: .triangles)]
            : [.init(indices: mesh.indices, primitiveType: .triangles)]
        let geometry = SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals), .init(textureCoordinates: uv)], elements: elements)
        accessoryMeshes[cacheKey] = geometry
        return geometry.copy() as? SCNGeometry
    }
    static func accessoryThumbnail(_ kind: String) -> UIImage? {
        guard let profile = DiyGeometry.profile(kind), let url = root?.appendingPathComponent(profile.thumbnail) else { return nil }
        let key = "geometry:\(kind)" as NSString
        if let cached = images.object(forKey: key) { return cached }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        images.setObject(image, forKey: key, cost: 160 * 160 * 4); return image
    }
    static func studioGeometry(_ studio: DiyMaterialStudio, imported: SCNGeometry? = nil) -> SCNGeometry? {
        guard studio.isValid else { return nil }
        let primitive = ["round", "disc", "barrel", "faceted"].contains(studio.templateId)
        let source = studio.source == "generated" ? imported
            : primitive ? geometry(radius: 0.5, shape: studio.templateId, axialLength: 1) : accessoryGeometry(studio.templateId)
        guard let source else { return nil }
        let baseRotation = primitive ? simd_quatf(angle: -.pi / 2, axis: SIMD3(0, 0, 1)) : simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        let radians = studio.rotation.map { Float($0 * .pi / 180) }
        let rotation = simd_quatf(angle: radians[0], axis: SIMD3(1, 0, 0))
            * simd_quatf(angle: radians[1], axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: radians[2], axis: SIMD3(0, 0, 1)) * baseRotation
        let points = vertices(of: source).map(rotation.act)
        guard let first = points.first, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { return nil }
        let lower = points.reduce(first, simd_min), upper = points.reduce(first, simd_max)
        let extent = upper - lower, center = (upper + lower) / 2
        guard extent.x > 0.000001, extent.y > 0.000001, extent.z > 0.000001 else { return nil }
        let diameter = Float(studio.dimensionsMm.max() ?? 10)
        let dimensions = SIMD3<Float>(studio.dimensionsMm.map(Float.init)) / diameter
        let scale = dimensions / extent
        let transformed = points.map { SCNVector3(($0 - center) * scale) }
        let normals = vertices(of: source, semantic: .normal).map { normal -> SCNVector3 in
            let n = rotation.act(normal) / scale
            return SCNVector3(simd_length_squared(n) > 0.000001 ? simd_normalize(n) : SIMD3(0, 1, 0))
        }
        let sources = [SCNGeometrySource(vertices: transformed), SCNGeometrySource(normals: normals)]
            + source.sources.filter { $0.semantic != .vertex && $0.semantic != .normal }
        let result = SCNGeometry(sources: sources, elements: source.elements)
        result.materials = source.materials.compactMap { $0.copy() as? SCNMaterial }
        return result
    }

    // Bake the imported hierarchy once so gravity, hit testing and bounds use
    // the same vertices while preserving each USDZ material and its textures.
    static func importedGeometry(_ root: SCNNode) -> SCNGeometry? {
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], uv: [CGPoint] = []
        var elements: [SCNGeometryElement] = [], materials: [SCNMaterial] = []
        var valid = true
        func append(_ node: SCNNode) {
            guard valid, let geometry = node.geometry else { return }
            let points = self.vertices(of: geometry), inputNormals = self.vertices(of: geometry, semantic: .normal)
            guard !points.isEmpty, points.count + vertices.count <= 150_000, node.skinner == nil, node.morpher == nil else { valid = false; return }
            let transform = node.simdWorldTransform
            let linear = simd_float3x3(SIMD3(transform.columns.0.x, transform.columns.0.y, transform.columns.0.z),
                                      SIMD3(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z),
                                      SIMD3(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z))
            guard abs(simd_determinant(linear)) > 0.00000001 else { valid = false; return }
            let normalTransform = simd_transpose(simd_inverse(linear)), offset = Int32(vertices.count)
            var localNormals = inputNormals.count == points.count ? inputNormals : Array(repeating: SIMD3<Float>.zero, count: points.count)
            for (index, element) in geometry.elements.enumerated() {
                guard element.primitiveType == .triangles, element.primitiveCount <= 100_000,
                      [1, 2, 4].contains(element.bytesPerIndex), element.data.count >= element.primitiveCount * 3 * element.bytesPerIndex else { valid = false; return }
                let indices: [Int32] = element.data.withUnsafeBytes { data in
                    (0..<element.primitiveCount * 3).map { i in
                        let byte = i * element.bytesPerIndex
                        switch element.bytesPerIndex {
                        case 1: return Int32(data.loadUnaligned(fromByteOffset: byte, as: UInt8.self))
                        case 2: return Int32(data.loadUnaligned(fromByteOffset: byte, as: UInt16.self))
                        default: return Int32(bitPattern: data.loadUnaligned(fromByteOffset: byte, as: UInt32.self))
                        }
                    }
                }
                guard indices.allSatisfy({ $0 >= 0 && Int($0) < points.count }) else { valid = false; return }
                if inputNormals.count != points.count {
                    for i in stride(from: 0, to: indices.count, by: 3) {
                        let a = Int(indices[i]), b = Int(indices[i + 1]), c = Int(indices[i + 2])
                        let normal = simd_cross(points[b] - points[a], points[c] - points[a])
                        localNormals[a] += normal; localNormals[b] += normal; localNormals[c] += normal
                    }
                }
                elements.append(SCNGeometryElement(indices: indices.map { $0 + offset }, primitiveType: .triangles))
                materials.append(geometry.materials.isEmpty ? SCNMaterial() : geometry.materials[index % geometry.materials.count])
            }
            for (index, point) in points.enumerated() {
                let world = transform * SIMD4(point, 1), normal = normalTransform * localNormals[index]
                guard world.x.isFinite, world.y.isFinite, world.z.isFinite else { valid = false; return }
                vertices.append(SCNVector3(world.x, world.y, world.z))
                normals.append(SCNVector3(simd_length_squared(normal) > 0.000001 ? simd_normalize(normal) : SIMD3(0, 1, 0)))
            }
            if let source = geometry.sources(for: .texcoord).first, source.usesFloatComponents,
               source.componentsPerVector >= 2, source.vectorCount == points.count, [4, 8].contains(source.bytesPerComponent) {
                let values: [CGPoint] = source.data.withUnsafeBytes { bytes in
                    (0..<source.vectorCount).map { i in
                        let offset = source.dataOffset + i * source.dataStride
                        guard offset >= 0, offset + source.bytesPerComponent * 2 <= bytes.count else { return .zero }
                        if source.bytesPerComponent == 4 { return CGPoint(x: CGFloat(bytes.loadUnaligned(fromByteOffset: offset, as: Float.self)), y: CGFloat(bytes.loadUnaligned(fromByteOffset: offset + 4, as: Float.self))) }
                        return CGPoint(x: bytes.loadUnaligned(fromByteOffset: offset, as: Double.self), y: bytes.loadUnaligned(fromByteOffset: offset + 8, as: Double.self))
                    }
                }
                uv.append(contentsOf: values)
            } else { uv.append(contentsOf: Array(repeating: .zero, count: points.count)) }
        }
        append(root)
        root.enumerateChildNodes { node, _ in append(node) }
        guard valid, !vertices.isEmpty, !elements.isEmpty else { return nil }
        let result = SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals), .init(textureCoordinates: uv)], elements: elements)
        result.materials = materials
        return result
    }
    static func cordGeometry(points input: [SIMD3<Double>], scale: Double) -> SCNGeometry {
        // Duplicate bore/arc junctions and vertical hanging segments need a
        // non-degenerate tube frame, including the closing ring seam.
        var points: [SIMD3<Double>] = []
        for point in input where point.x.isFinite && point.y.isFinite && point.z.isFinite {
            if let previous = points.last, simd_length_squared(point - previous) < 0.00000001 { continue }
            points.append(point)
        }
        guard points.count >= 2 else { return SCNGeometry() }
        let closed = simd_length_squared(points[0] - points[points.count - 1]) < 0.00000001
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], indices: [Int32] = []
        let sides = 6
        var previousNormal: SIMD3<Float>?
        var firstNormal: SIMD3<Float>?
        for index in points.indices {
            let before = points[index == 0 && closed ? points.count - 2 : max(0, index - 1)]
            let after = points[index == points.count - 1 && closed ? 1 : min(points.count - 1, index + 1)]
            var direction = after - before
            if simd_length_squared(direction) < 0.00000001 {
                direction = index + 1 < points.count ? points[index + 1] - points[index] : points[index] - points[index - 1]
            }
            let tangent = simd_normalize(SIMD3<Float>(Float(direction.x), Float(direction.y), Float(direction.z)))
            let reference: SIMD3<Float> = abs(tangent.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
            var normal = simd_normalize(simd_cross(tangent, reference))
            if let previousNormal {
                let transported = previousNormal - tangent * simd_dot(previousNormal, tangent)
                if simd_length_squared(transported) > 0.000001 { normal = simd_normalize(transported) }
            }
            if index == 0 { firstNormal = normal }
            if closed && index == points.count - 1, let firstNormal { normal = firstNormal }
            previousNormal = normal
            let binormal = simd_cross(tangent, normal)
            for side in 0..<sides {
                let angle = Float(side) / Float(sides) * 2 * .pi, n = cos(angle) * normal + sin(angle) * binormal
                let p = points[index] * scale, radius = Float(0.4 * scale)
                vertices.append(SCNVector3(Float(p.x) + n.x * radius, Float(p.y) + n.y * radius, Float(p.z) + n.z * radius)); normals.append(SCNVector3(n))
                if index < points.count - 1 {
                    let a = Int32(index * sides + side), b = Int32(index * sides + (side + 1) % sides), c = a + Int32(sides), d = b + Int32(sides)
                    indices.append(contentsOf: [a, b, c, b, d, c])
                }
            }
        }
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals)], elements: [.init(indices: indices, primitiveType: .triangles)])
    }
    static func vertices(of geometry: SCNGeometry, semantic: SCNGeometrySource.Semantic = .vertex) -> [SIMD3<Float>] {
        guard let source = geometry.sources(for: semantic).first, source.usesFloatComponents,
              source.componentsPerVector >= 3, [4, 8].contains(source.bytesPerComponent) else { return [] }
        let data = source.data, componentSize = source.bytesPerComponent
        return data.withUnsafeBytes { bytes in
            (0..<source.vectorCount).compactMap { index -> SIMD3<Float>? in
                let offset = source.dataOffset + index * source.dataStride
                guard offset >= 0, offset + componentSize * 3 <= bytes.count else { return nil }
                func component(_ axis: Int) -> Float {
                    let at = offset + axis * componentSize
                    return componentSize == 4 ? bytes.loadUnaligned(fromByteOffset: at, as: Float.self) : Float(bytes.loadUnaligned(fromByteOffset: at, as: Double.self))
                }
                return SIMD3(component(0), component(1), component(2))
            }
        }
    }

    static func geometry(radius: CGFloat, shape: String, axialLength: CGFloat? = nil) -> SCNGeometry {
        let r = Float(radius), hole = r * (shape == "pendant" ? 0.3 : 0.13)
        var profile: [(Float, Float)] = []
        if shape == "disc" || shape == "barrel" {
            let half = axialLength.map { Float($0 / 2) } ?? r * (shape == "disc" ? 0.45 : 1.15), width = r * (shape == "barrel" ? 0.85 : 1)
            profile = [(hole,-half),(width*0.92,-half),(width,-half*0.8),(width,half*0.8),(width*0.92,half),(hole,half),(hole,-half)]
        } else {
            let limit = acos(hole / r)
            for i in 0...32 { let angle = -limit + 2 * limit * Float(i) / 32; profile.append((r * cos(angle), r * sin(angle))) }
            profile.append(profile[0])
        }
        let segments = shape == "faceted" ? 12 : 48
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], uv: [CGPoint] = [], indices: [Int32] = []
        for i in 0...segments {
            let angle = Float(i) / Float(segments) * 2 * .pi, sinA = sin(angle), cosA = cos(angle)
            for j in profile.indices {
                let point = profile[j], before = profile[max(0, j-1)], after = profile[min(profile.count-1,j+1)]
                let dx = after.0 - before.0, dy = after.1 - before.1, length = max(0.00001, hypot(dx, dy))
                vertices.append(SCNVector3(point.0 * sinA, point.1, point.0 * cosA))
                normals.append(SCNVector3(dy / length * sinA, -dx / length, dy / length * cosA))
                uv.append(CGPoint(x: Double(i) / Double(segments), y: Double(j) / Double(profile.count - 1)))
                if i < segments, j < profile.count - 1 {
                    let a = Int32(i * profile.count + j), b = a + Int32(profile.count)
                    indices.append(contentsOf: [a,b,a+1,b,b+1,a+1])
                }
            }
        }
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals), .init(textureCoordinates: uv)], elements: [.init(indices: indices, primitiveType: .triangles)])
    }
}

// The profiles use the same suspension-eye coordinate system as the stock H5 charms.
// Keep artist-authored templates and uploaded meshes untouched.
extension DiyMaterialAppearance {
    static func carvedCharm(_ kind: String) -> SCNGeometry? {
        guard kind == "pendant_gourd" || kind == "pendant_peace" else { return nil }
        let gourd = kind == "pendant_gourd"
        let profile: [SIMD2<Float>] = gourd
            ? [[0,0.084],[0.05,0.10],[0.086,0.136],[0.121,0.198],[0.125,0.25],[0.11,0.31],
               [0.076,0.362],[0.065,0.397],[0.08,0.44],[0.143,0.514],[0.181,0.592],[0.19,0.68],
               [0.17,0.764],[0.121,0.831],[0.058,0.86],[0,0.87]]
            : [[0.123,-0.052],[0.151,-0.081],[0.224,-0.102],[0.348,-0.094],[0.416,-0.066],
               [0.445,-0.026],[0.445,0.026],[0.416,0.066],[0.348,0.094],[0.224,0.102],[0.151,0.081],
               [0.123,0.052],[0.116,0],[0.123,-0.052]]
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uv: [CGPoint] = []
        var stone: [Int32] = [], brass: [Int32] = []
        let segments = 48
        func sample(_ row: Int) -> SIMD2<Float> {
            let position = Float(max(0, min(segments, row))) * Float(profile.count - 1) / Float(segments)
            let i = min(profile.count - 2, Int(position))
            let t = position - Float(i)
            let a = profile[max(0, i-1)], b = profile[i], c = profile[i+1], d = profile[min(profile.count-1, i+2)]
            let v = (c-a) * 0.5, w = (d-b) * 0.5
            let cubic = 2 * (b-c) + v + w
            let square = 3 * (c-b) - 2 * v - w
            return ((cubic * t + square) * t + v) * t + b
        }
        for row in 0...segments {
            let point = sample(row)
            let direction = simd_normalize(sample(row + 1) - sample(row - 1))
            for k in 0...segments {
                let angle = 2 * Float.pi * Float(k) / Float(segments)
                let x = sin(angle), y = cos(angle)
                if gourd {
                    vertices.append(SCNVector3(point.x * x, -point.x * y, point.y))
                    normals.append(SCNVector3(direction.y * x, -direction.y * y, -direction.x))
                } else {
                    vertices.append(SCNVector3(point.x * x, point.y, 0.485 + point.x * y))
                    normals.append(SCNVector3(direction.y * x, -direction.x, direction.y * y))
                }
                uv.append(CGPoint(x: Double(k) / Double(segments), y: Double(row) / Double(segments)))
                guard row > 0, k > 0 else { continue }
                let right = Int32(vertices.count - 1), left = right - Int32(segments + 1)
                stone += [left - 1, left, right, left - 1, right, right - 1]
            }
        }
        func metalTube(_ path: [SIMD3<Float>], thickness: Float, axis: SIMD3<Float>) {
            let first = Int32(vertices.count), sides = 10
            for i in path.indices {
                let tangent = simd_normalize(path[(i + 1) % path.count] - path[(i + path.count - 1) % path.count])
                let outward = simd_normalize(simd_cross(tangent, axis))
                let across = simd_cross(outward, tangent)
                for j in 0..<sides {
                    let phi = Float(j) / Float(sides) * 2 * Float.pi
                    let normal = outward * cos(phi) + across * sin(phi)
                    vertices.append(SCNVector3(path[i] + normal * thickness))
                    normals.append(SCNVector3(normal))
                    uv.append(.zero)
                    let a = first + Int32(i * sides + j)
                    let b = first + Int32(i * sides + (j+1) % sides)
                    let c = first + Int32(((i+1) % path.count) * sides + j)
                    let d = first + Int32(((i+1) % path.count) * sides + (j+1) % sides)
                    brass += [a,c,d, a,d,b]
                }
            }
        }
        let angles = (0..<32).map { Float($0) / 16 * Float.pi }
        let eye: [SIMD3<Float>] = angles.map { SIMD3(0, sin($0)*0.053, cos($0)*0.053) }
        metalTube(eye, thickness: 0.014, axis: [1,0,0])
        if gourd {
            for z: Float in [0.115, 0.386] {
                let trim: [SIMD3<Float>] = angles.map { SIMD3(sin($0)*0.065, cos($0)*0.065, z) }
                metalTube(trim, thickness: 0.011, axis: [0,0,1])
            }
            let cap: [SIMD3<Float>] = angles.map { SIMD3(sin($0)*0.031, cos($0)*0.031, 0.078) }
            metalTube(cap, thickness: 0.031, axis: [0,0,1])
        } else {
            for side: Float in [-1, 1] {
                let strap: [SIMD3<Float>] = [[0,0,0.012],[side*0.014,0.084,0.055],[side*0.029,0.12,0.20],
                                              [side*0.042,0.10,0.355],[side*0.038,0,0.422],[side*0.042,-0.10,0.355],
                                              [side*0.029,-0.12,0.20],[side*0.014,-0.084,0.055]]
                metalTube(strap, thickness: 0.0105, axis: [1,0,0])
            }
        }
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals), .init(textureCoordinates: uv)],
                           elements: [.init(indices: stone, primitiveType: .triangles), .init(indices: brass, primitiveType: .triangles)])
    }

    static func metalLink() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.78, green: 0.58, blue: 0.31, alpha: 1)
        material.metalness.contents = 0.76
        material.roughness.contents = 0.32
        material.isDoubleSided = true
        return material
    }
}
