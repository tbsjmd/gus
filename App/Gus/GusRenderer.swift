import AppKit
import GusKit
import Metal
import simd

/// Turns a GusBody into pixels. One is shared by every window; it holds no state about a visit.
final class GusRenderer: @unchecked Sendable {
    /// Must match Uniforms in GusShader.
    private struct Uniforms {
        var camera = matrix_identity_float4x4, light = matrix_identity_float4x4
        var slab = SIMD4<Float>.zero, gus = SIMD4<Float>.zero, bend = SIMD4<Float>.zero
        var eye = SIMD4<Float>.zero, ground = SIMD4<Float>.zero, misc = SIMD4<Float>.zero
        var eyes = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
        var lids = (SIMD4<Float>.zero, SIMD4<Float>.zero)
    }
    private struct Mesh { let vertices: MTLBuffer, indices: MTLBuffer, count: Int }

    static let format = MTLPixelFormat.bgra8Unorm
    static let samples = 4

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let main, shadow: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let body, window, floor: Mesh
    private let papers: [MTLTexture]
    private let shadowMap: MTLTexture

    /// Takes about a third of a second the first time, so call it away from the main thread.
    init() throws {
        struct Unavailable: Error {}
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw Unavailable() }
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: GusShader.source, options: nil)

        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "gusVertex")
        d.fragmentFunction = library.makeFunction(name: "gusFragment")
        d.colorAttachments[0].pixelFormat = Self.format
        d.depthAttachmentPixelFormat = .depth32Float
        d.rasterSampleCount = Self.samples
        main = try device.makeRenderPipelineState(descriptor: d)
        let s = MTLRenderPipelineDescriptor()
        s.vertexFunction = library.makeFunction(name: "gusShadow")
        s.depthAttachmentPixelFormat = .depth32Float
        shadow = try device.makeRenderPipelineState(descriptor: s)

        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        let map = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 2048, height: 2048, mipmapped: false)
        map.usage = [.renderTarget, .shaderRead]
        map.storageMode = .private
        guard let depth = device.makeDepthStencilState(descriptor: ds), let shadowMap = device.makeTexture(descriptor: map),
              let body = Self.upload(GusMesh.gus(), device), let window = Self.upload(GusMesh.slab(), device),
              let floor = Self.upload(GusMesh.floor, device) else { throw Unavailable() }
        self.depth = depth
        self.shadowMap = shadowMap
        self.body = body
        self.window = window
        self.floor = floor
        papers = try Paper.all.map { try Self.texture($0, device, queue) }
    }

    private static func upload(_ mesh: GusMesh, _ device: MTLDevice) -> Mesh? {
        guard let v = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * 4),
              let i = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 2) else { return nil }
        return Mesh(vertices: v, indices: i, count: mesh.indices.count)
    }

    private static func texture(_ paper: Paper, _ device: MTLDevice, _ queue: MTLCommandQueue) throws -> MTLTexture {
        struct Failed: Error {}
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: Paper.width, height: Paper.height, mipmapped: true)
        d.usage = [.shaderRead, .renderTarget]
        guard let picture = paper.draw(), let data = picture.data, let t = device.makeTexture(descriptor: d),
              let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw Failed() }
        t.replace(region: MTLRegionMake2D(0, 0, Paper.width, Paper.height), mipmapLevel: 0, withBytes: data, bytesPerRow: picture.bytesPerRow)
        blit.generateMipmaps(for: t)
        blit.endEncoding()
        commands.commit()
        return t
    }

    // MARK: Drawing

    /// Colour and depth for one window size, resolved into the window's own texture.
    final class Surface {
        fileprivate let color, depth: MTLTexture
        let width, height: Int

        init?(_ renderer: GusRenderer, width: Int, height: Int) {
            self.width = width
            self.height = height
            func make(_ format: MTLPixelFormat) -> MTLTexture? {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
                d.textureType = .type2DMultisample
                d.sampleCount = GusRenderer.samples
                d.usage = .renderTarget
                // Apple's own chips never need to keep these in memory; Intel Macs do.
                d.storageMode = renderer.device.supportsFamily(.apple1) ? .memoryless : .private
                return renderer.device.makeTexture(descriptor: d)
            }
            guard let color = make(GusRenderer.format), let depth = make(.depth32Float) else { return nil }
            self.color = color
            self.depth = depth
        }
    }

    /// `origin` is the bottom left of the view and `size` its size, both in the points Shot uses.
    func draw(_ gus: GusBody, breath: Double, origin: SIMD2<Double>, size: SIMD2<Double>, tilt: SIMD2<Double> = .zero,
              surface: Surface, to target: MTLTexture) -> MTLCommandBuffer? {
        guard let commands = queue.makeCommandBuffer() else { return nil }
        var u = uniforms(gus, breath: breath, origin: origin, size: size, tilt: tilt)

        let dark = MTLRenderPassDescriptor()
        dark.depthAttachment.texture = shadowMap
        dark.depthAttachment.loadAction = .clear
        dark.depthAttachment.storeAction = .store
        dark.depthAttachment.clearDepth = 1
        guard let first = commands.makeRenderCommandEncoder(descriptor: dark) else { return nil }
        first.setRenderPipelineState(shadow)
        first.setDepthStencilState(depth)
        objects(first, &u)
        first.endEncoding()

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = surface.color
        pass.colorAttachments[0].resolveTexture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        let bg = gus.shot.background
        func encode(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
        pass.colorAttachments[0].clearColor = MTLClearColor(red: encode(bg.x), green: encode(bg.y), blue: encode(bg.z), alpha: 1)
        pass.depthAttachment.texture = surface.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let second = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        second.setRenderPipelineState(main)
        // A cover is a big window and he's a small part of it, so only the pixels near him are worth any work.
        let px = Double(surface.width) / size.x, r = gus.shot.scale * px
        let cx = (gus.shot.x - origin.x) * px, cy = Double(surface.height) - (gus.shot.floor - origin.y) * px
        let left = Self.pixel(cx - 5 * r, surface.width), right = Self.pixel(cx + 5 * r, surface.width)
        let top = Self.pixel(cy - 9 * r, surface.height), bottom = Self.pixel(cy + 2.5 * r, surface.height)
        guard right > left, bottom > top else { second.endEncoding(); return commands }
        second.setScissorRect(MTLScissorRect(x: left, y: top, width: right - left, height: bottom - top))
        second.setDepthStencilState(depth)
        second.setFragmentTexture(shadowMap, index: 1)
        second.setFragmentTexture(papers[0], index: 0)
        u.misc.w = 2
        draw(floor, second, &u)
        objects(second, &u)
        second.endEncoding()
        return commands
    }

    private static func pixel(_ v: Double, _ most: Int) -> Int { Int(min(max(v, 0), Double(most))) }

    private func objects(_ encoder: MTLRenderCommandEncoder, _ u: inout Uniforms) {
        for (i, paper) in Paper.all.enumerated() {
            u.slab = SIMD4(Float(i), paper.yaw, paper.x, paper.z)
            u.misc.z = paper.wide
            u.misc.w = 0
            encoder.setFragmentTexture(papers[i], index: 0)
            draw(window, encoder, &u)
        }
        u.misc.w = 1
        draw(body, encoder, &u)
    }

    private func draw(_ mesh: Mesh, _ encoder: MTLRenderCommandEncoder, _ u: inout Uniforms) {
        encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
        encoder.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint16, indexBuffer: mesh.indices, indexBufferOffset: 0)
    }

    private func uniforms(_ gus: GusBody, breath: Double, origin: SIMD2<Double>, size: SIMD2<Double>, tilt: SIMD2<Double>) -> Uniforms {
        let shot = gus.shot, eyes = gus.gaze
        let scale = shot.scale * (1 - 0.4 * shot.spread)
        let yaw = shot.yaw + tilt.x, pitch = shot.pitch + tilt.y
        // The lens moves instead of the camera, so Gus looks the same wherever he is on screen.
        let away = 9.0, near = 3.0, far = 22.0, look = SIMD3(shot.spread * 1.04, 1.15, 0)
        let eye = look + away * SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
        let f = scale * away / (size.y / 2)
        let center = SIMD2(shot.x - origin.x, shot.floor - origin.y + 1.2 * scale)
        let lens = float4x4(rows: [
            SIMD4(Float(f * size.y / size.x), 0, Float(1 - 2 * center.x / size.x), 0),
            SIMD4(0, Float(f), Float(1 - 2 * center.y / size.y), 0),
            SIMD4(0, 0, Float(far / (near - far)), Float(far * near / (near - far))),
            SIMD4(0, 0, -1, 0),
        ])
        let reach: Float = 3.6
        let sun = float4x4(diagonal: SIMD4(1 / reach, 1 / reach, -1 / 16, 1))
        let b = shot.background, p = eyes.points
        func pair(_ i: Int) -> SIMD4<Float> { SIMD4(Float(p[i].x), Float(p[i].y), Float(p[i + 1].x), Float(p[i + 1].y)) }
        func lid(_ i: Int, _ pen: Double) -> SIMD4<Float> {
            SIMD4(Float((p[i].x + p[i + 2].x) / 2), Float((p[i].y + p[i + 2].y) / 4 + p[i + 1].y / 2), Float(gus.openness), Float(pen))
        }
        return Uniforms(
            camera: lens * Self.looking(from: eye, at: look),
            light: sun * Self.looking(from: SIMD3(-0.3806, 0.8011, 0.4617) * 8 + SIMD3(0, 0.8, 0), at: SIMD3(0, 0.8, 0)),
            gus: SIMD4(Float(gus.x), Float(gus.y), Float(gus.z), Float(shot.turn)),
            bend: SIMD4(Float(gus.squash + breath), Float(gus.leanX), 0, Float(gus.roll)),
            eye: SIMD4(Float(eye.x), Float(eye.y), Float(eye.z), 1),
            ground: SIMD4(Float(b.x), Float(b.y), Float(b.z), 1),
            misc: SIMD4(Float(gus.press), Float(gus.contact), 1, 0),
            eyes: (pair(0), pair(2), pair(4)),
            lids: (lid(0, eyes.pens.x), lid(3, eyes.pens.y)))
    }

    private static func looking(from eye: SIMD3<Double>, at: SIMD3<Double>) -> float4x4 {
        let z = normalize(eye - at), x = normalize(cross(SIMD3(0, 1, 0), z)), y = cross(z, x)
        func row(_ a: SIMD3<Double>) -> SIMD4<Float> { SIMD4(Float(a.x), Float(a.y), Float(a.z), Float(-dot(a, eye))) }
        return float4x4(rows: [row(x), row(y), row(z), SIMD4(0, 0, 0, 1)])
    }
}

/// One of the owner's windows in the pile.
struct Paper {
    static let width = 2048, height = 320
    static let all = [
        Paper(name: "Work", body: 0xFFFFFF, bar: 0xEDA4B5, wide: 1.02, yaw: 0.06, x: -0.05, z: 0),
        Paper(name: "Photos", body: 0xF3F4BE, bar: 0xD9DB8F, wide: 0.93, yaw: -0.09, x: 0.05, z: 0.02),
        Paper(name: "Messages", body: 0xEDA4B5, bar: 0xD9869A, wide: 0.97, yaw: 0.1, x: -0.04, z: -0.01),
    ]
    let name: String, body: Int, bar: Int
    let wide, yaw, x, z: Float

    /// What's printed round its edge.
    func draw() -> CGContext? {
        guard let g = CGContext(data: nil, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        g.translateBy(x: 0, y: CGFloat(Self.height))
        g.scaleBy(x: 1, y: -1)
        g.setFillColor(color(body))
        g.fill(CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        g.setFillColor(color(bar))
        g.fill(CGRect(x: 0, y: 0, width: Self.width, height: 150))
        g.setFillColor(color(0x47312B))
        for i in 0..<3 { g.fillEllipse(in: CGRect(x: 135 + i * 52, y: 89, width: 30, height: 30)) }
        let ink = NSAttributedString(string: name, attributes: [.font: Brand.nsFont(62, .bold), .foregroundColor: NSColor(cgColor: color(0x47312B))!])
        let line = CTLineCreateWithAttributedString(ink)
        g.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        g.textPosition = CGPoint(x: 318, y: 126)
        CTLineDraw(line, g)
        g.setFillColor(color(0x47312B, 0.16))
        func pill(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            let r = min(CGFloat(h) / 2, 18)
            g.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil))
            g.fillPath()
        }
        switch name {
        case "Messages": pill(130, 190, 420, 46); pill(130, 250, 260, 46); pill(1330, 190, 560, 46)
        case "Photos": for i in 0..<9 { pill(130 + i * 200, 186, 170, 120) }
        default: pill(130, 190, 980, 24); pill(130, 232, 1240, 24); pill(130, 274, 760, 24)
        }
        return g
    }
}

/// Points as x, y, z, normal x, y, z, paint u, v.
struct GusMesh {
    var vertices: [Float] = []
    var indices: [UInt16] = []

    static let floor: GusMesh = {
        let corners: [(Float, Float)] = [(-6, -6), (6, -6), (-6, 6), (6, 6)]
        return GusMesh(vertices: corners.flatMap { [$0.0, 0, $0.1, 0, 1, 0, 0, 0] }, indices: [0, 2, 1, 1, 2, 3])
    }()

    private mutating func grid(from base: Int, rows: Int, columns: Int) {
        for j in 0..<rows {
            for i in 0..<columns {
                let a = base + j * (columns + 1) + i, b = a + columns + 1
                indices += [a, b, a + 1, a + 1, b, b + 1].map(UInt16.init)
            }
        }
    }

    private typealias Curve = [SIMD2<Double>]

    /// One side of the mascot's outline, as a function from height to x.
    private static func side(_ curves: Curve...) -> (Double) -> Double {
        var points = curves.flatMap { p in
            (0...160).map { i -> SIMD2<Double> in
                let t = Double(i) / 160, s = 1 - t
                let ends = p[0] * (s * s * s) + p[3] * (t * t * t)
                return ends + p[1] * (3 * s * s * t) + p[2] * (3 * s * t * t)
            }
        }
        for i in 1..<points.count { points[i].y = max(points[i].y, points[i - 1].y + 1e-6) }
        return { y in
            guard let i = points.firstIndex(where: { $0.y >= y }) else { return points.last!.x }
            if i == 0 { return points[0].x }
            let a = points[i - 1], b = points[i]
            return a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
        }
    }

    /// Gus, turned from his flat outline in Assets/Mascot. 100 units there are 1 here.
    static func gus() -> GusMesh {
        let rings = 72, around = 96
        let right = side([[98, 8], [150, 4], [186, 46], [192, 104]], [[192, 104], [197, 152], [178, 172], [104, 172]])
        let left = side([[98, 8], [48, 12], [14, 54], [9, 110]], [[9, 110], [5, 156], [30, 172], [104, 172]])
        // Half rings too, because the slope of the surface is measured between them.
        let outline = (0...rings * 2).map { k -> (y: Double, mid: Double, half: Double) in
            let y = 8 + 164 * (1 - cos(.pi * Double(k) / Double(rings * 2))) / 2
            if k == 0 { return (y, 98, 0) }
            if k == rings * 2 { return (y, 104, 0) }
            let l = left(y), r = right(y)
            return (y, (l + r) / 2, (r - l) / 2)
        }
        func at(_ k: Int, _ i: Double) -> SIMD3<Double> {
            let o = outline[min(max(k, 0), rings * 2)], f = 2 * .pi * i / Double(around)
            return [o.mid + o.half * cos(f), o.y, o.half * 0.9 * sin(f)]
        }
        var mesh = GusMesh()
        for j in 0...rings {
            for i in 0...around {
                let a = Double(i), p = at(j * 2, a), f = 2 * .pi * a / Double(around)
                var n: SIMD3<Double> = j == 0 ? [0, 1, 0] : [0, -1, 0]
                if j > 0, j < rings {
                    let flip = SIMD3<Double>(1, -1, 1)
                    n = normalize(cross((at(j * 2, a + 0.5) - at(j * 2, a - 0.5)) * flip, (at(j * 2 + 1, a) - at(j * 2 - 1, a)) * flip))
                    if n.x * cos(f) + n.z * sin(f) < 0 { n = -n }
                }
                mesh.vertices += [(p.x - 104) / 100, (172 - p.y) / 100, p.z / 100, n.x, n.y, n.z, p.x, p.y].map(Float.init)
            }
        }
        mesh.grid(from: 0, rows: rings, columns: around)
        return mesh
    }

    /// A window: a slab with every edge rounded.
    static func slab() -> GusMesh {
        let half = SIMD3<Double>(1.06, 0.165, 0.76), r = 0.1
        func line(_ h: Double, _ n: Int) -> [Double] {
            let edge = (1...6).map { h - r + r * tan(.pi / 4 * Double($0) / 6) }
            return edge.map { -$0 }.reversed() + (0...n).map { (h - r) * (2 * Double($0) / Double(n) - 1) } + edge
        }
        let lines = [line(half.x, 40), line(half.y, 4), line(half.z, 28)]
        var mesh = GusMesh()
        for n in 0..<3 {
            for s in [1.0, -1.0] {
                let a = (n + 1) % 3, b = (n + 2) % 3, base = mesh.vertices.count / 8
                for x in lines[a] {
                    for y in lines[b] {
                        var p = SIMD3<Double>()
                        p[n] = s * half[n]; p[a] = x; p[b] = y
                        let inner = simd_clamp(p, r - half, half - r), d = normalize(p - inner), q = inner + d * r
                        mesh.vertices += [q.x, q.y, q.z, d.x, d.y, d.z, q.x / half.x / 2 + 0.5, q.y / half.y / 2 + 0.5].map(Float.init)
                    }
                }
                mesh.grid(from: base, rows: lines[a].count - 1, columns: lines[b].count - 1)
            }
        }
        return mesh
    }
}
