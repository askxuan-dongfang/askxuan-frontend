import Foundation
import SceneKit
import Compression

struct ShifangPlace: Decodable, Identifiable, Hashable {
    let id: String
    let site, hall: Int
    let room, region, zone, venue, reference, city, title, name, note, model, chant: String
}

struct ShifangDirectory: Decodable {
    let version: Int
    let maintenance: Bool
    let message: String
    let places: [ShifangPlace]
}

struct ShifangArchive: Decodable {
    struct Mesh: Decodable { let count, indices, offset, length: Int; let across: Double }
    struct Slip: Decodable { let title, note: String }
    let directory: ShifangDirectory
    let lines: [Slip]
    let meshes: [String: Mesh]

    static let bundled: Self? = {
        guard let url = Bundle.main.url(forResource: "Shifang", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }()

    func dailyIndex(zone: String, now: Date = .now) -> Int {
        let local = TimeZone(identifier: zone) ?? .current
        return Int((now.timeIntervalSince1970 + Double(local.secondsFromGMT(for: now))) / 86400) % lines.count
    }
}

/// Native SceneKit rendering of the same quantized room meshes as the online exhibition.
enum ShifangSculpture {
    private static let archive: Data? = {
        guard let url = Bundle.main.url(forResource: "Shifang", withExtension: "mesh") else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }()

    static func mesh(_ name: String) -> SCNGeometry? {
        guard let info = ShifangArchive.bundled?.meshes[name], let archive,
              info.offset + info.length <= archive.count else { return nil }
        var raw = [UInt8](repeating: 0, count: info.count * 16 + info.indices * 2)
        let decoded = archive.withUnsafeBytes { bytes in
            let compressed = bytes.bindMemory(to: UInt8.self).baseAddress!.advanced(by: info.offset)
            return compression_decode_buffer(&raw, raw.count, compressed, info.length, nil, COMPRESSION_ZLIB)
        }
        guard decoded == raw.count else { return nil }
        var vertices = [SCNVector3]()
        var normals = [SCNVector3]()
        var colors = [Float]()
        let palette = (0...255).map { pow(Float($0) / 255, 2.2) }
        let scale = Float(info.across) / 65535
        raw.withUnsafeBytes { bytes in
            let v = bytes.bindMemory(to: UInt16.self)
            for index in 0..<info.count {
                let i = index * 8
                let p = index * 16
                let x = (Float(v[i]) - 32767) * scale
                let z = (Float(v[i + 2]) - 32767) * scale
                vertices.append(SCNVector3(x, Float(v[i + 1]) / 65535 - 0.5, z))
                normals.append(SCNVector3((Float(raw[p + 12]) - 128) / 127, (Float(raw[p + 13]) - 128) / 127,
                                          (Float(raw[p + 14]) - 128) / 127))
                colors.append(palette[Int(raw[p + 8])])
                colors.append(palette[Int(raw[p + 9])])
                colors.append(palette[Int(raw[p + 10])])
                colors.append(1)
            }
        }
        let color = SCNGeometrySource(data: colors.withUnsafeBytes { Data($0) }, semantic: .color, vectorCount: info.count,
                                      usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4,
                                      dataOffset: 0, dataStride: 16)
        let faces = SCNGeometryElement(data: Data(raw.suffix(info.indices * 2)), primitiveType: .triangles,
                                       primitiveCount: info.indices / 3, bytesPerIndex: 2)
        return SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals), color], elements: [faces])
    }
}
