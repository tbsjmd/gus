import GusKit

/// Draws Gus and his pile: the same picture as Website/gus.js. It's compiled when Gus opens, because Apple's
/// command line tools can't compile Metal ahead of time.
enum GusShader {
    private static func list(_ numbers: [Double]) -> String { numbers.map { String($0) }.joined(separator: ", ") }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float4x4 camera, light;
        float4 slab;     // index, yaw, x, z
        float4 gus;      // x, y, z, yaw
        float4 bend;     // squash, lean x, unused, roll
        float4 eye;      // where the camera is
        float4 ground;   // background, linear
        float4 misc;     // press, contact, how wide this window is, kind: 0 window, 1 Gus, 2 floor
        float4 eyes[3];  // two eyes, three points each
        float4 lids[2];  // centre x, centre y, how open, pen
    };

    constant float H[3] = { \(list(Pile.thickness)) };
    constant float DENT[3] = { \(list(Pile.dent)) };
    constant float PUFF = \(Pile.puff), GAP = \(Pile.gap);

    // MARK: Shapes

    float thick(int k, float2 q, float press) {
        return max(.07, H[k] * (1. + PUFF * (1. - press)) - DENT[k] * press * exp(-dot(q, q) / .5));
    }
    float3 slab(float3 p, constant Uniforms &u) {
        int i = int(u.slab.x);
        float press = u.misc.x, v = p.y / .33 + .5;
        float bulge = 1. + .04 * press * sin(clamp(v, 0., 1.) * 3.1416);
        float c = cos(u.slab.y), s = sin(u.slab.y);
        float2 q = float2x2(float2(c, s), float2(-s, c)) * (p.xz * float2(u.misc.z, 1.) * bulge) + u.slab.zw;
        float y = 0.;
        for (int k = 0; k < i; k++) y += thick(k, q, press) + GAP;
        y += .03 * press * float(i) * q.x * q.x;
        return float3(q.x, y + v * thick(i, q, press), q.y);
    }
    float3 gus(float3 p, constant Uniforms &u) {
        float h = p.y / 1.64;
        p.y *= 1. - u.bend.x;
        p.xz *= 1. + u.bend.x * (.75 - .35 * h);
        p.xz += u.bend.yz * h * h;
        p.y -= dot(u.bend.yz, u.bend.yz) * h * .25;
        float c = cos(u.bend.w), s = sin(u.bend.w);
        p.xy = float2x2(float2(c, s), float2(-s, c)) * p.xy;
        c = cos(u.gus.w); s = sin(u.gus.w);
        p.xz = float2x2(float2(c, -s), float2(s, c)) * p.xz;
        return p + u.gus.xyz;
    }
    float3 deform(float3 p, constant Uniforms &u) {
        return u.misc.w < .5 ? slab(p, u) : u.misc.w < 1.5 ? gus(p, u) : p;
    }

    struct Point {
        float4 position [[position]];
        float3 world, normal;
        float2 paint;
        float front, height;
    };

    vertex Point gusVertex(uint id [[vertex_id]], const device float *mesh [[buffer(0)]],
                           constant Uniforms &u [[buffer(1)]]) {
        const device float *f = mesh + id * 8;
        float3 p(f[0], f[1], f[2]), n(f[3], f[4], f[5]);
        float3 t = normalize(abs(n.y) < .9 ? cross(n, float3(0, 1, 0)) : cross(n, float3(1, 0, 0)));
        float3 b = cross(n, t);
        const float e = .01;
        Point o;
        o.world = deform(p, u);
        o.normal = u.misc.w > 1.5 ? float3(0, 1, 0)
            : cross(deform(p + t * e, u) - o.world, deform(p + b * e, u) - o.world);
        o.paint = float2(f[6], f[7]);
        o.front = n.z;
        o.height = p.y;
        o.position = u.camera * float4(o.world, 1.);
        return o;
    }

    vertex float4 gusShadow(uint id [[vertex_id]], const device float *mesh [[buffer(0)]],
                            constant Uniforms &u [[buffer(1)]]) {
        const device float *f = mesh + id * 8;
        return u.light * float4(deform(float3(f[0], f[1], f[2]), u), 1.);
    }

    // MARK: Light

    constant float3 SUN = float3(-.3806, .8011, .4617);

    float noise(float2 p) { return fract(52.9829189 * fract(dot(p, float2(.06711056, .00583715)))); }

    float lit(float3 w, float3 n, float soft, float2 pixel, depth2d<float> shadow, constant Uniforms &u) {
        constexpr sampler near(filter::linear, address::clamp_to_edge, compare_func::less_equal);
        float3 q = (u.light * float4(w + n * .025, 1.)).xyz;
        q.xy = q.xy * float2(.5, -.5) + .5;
        float a = noise(pixel) * 6.2832, s = 0.;
        for (int i = 0; i < 20; i++) {
            float r = sqrt((float(i) + .5) / 20.) * soft, t = a + float(i) * 2.39996;
            s += shadow.sample_compare(near, q.xy + r * float2(cos(t), sin(t)), q.z - .0016);
        }
        return s / 20.;
    }

    float softbox(float3 d, float3 c, float2 size, float r) {
        float3 x = normalize(cross(float3(0, 1, 0), c)), y = cross(c, x);
        float k = dot(d, c);
        float2 q = abs(float2(dot(d, x), dot(d, y)) / max(k, .05));
        return step(0., k) * smoothstep(size.x + r, size.x - r, q.x) * smoothstep(size.y + r, size.y - r, q.y);
    }
    // A studio: the background colour all round, one big soft light, one tall strip.
    float3 studio(float3 d, float r, float3 ground) {
        float3 c = mix(ground * .7, float3(1), smoothstep(-.5, 1., d.y));
        c += 5.5 * softbox(d, normalize(float3(-.62, .72, .52)), float2(.42, .3), .06 + r * .7);
        c += 1.7 * softbox(d, normalize(float3(.95, .3, .12)), float2(.13, .7), .05 + r * .5);
        return c;
    }

    // Distance to an eye, and the direction out of it.
    float3 eyeAt(float2 q, int i, constant Uniforms &u) {
        float4 lid = u.lids[i];
        q.y = lid.y + (q.y - lid.y) / lid.z;
        float2 a = i == 0 ? u.eyes[0].xy : u.eyes[1].zw;
        float2 b = i == 0 ? u.eyes[0].zw : u.eyes[2].xy;
        float2 c = i == 0 ? u.eyes[1].xy : u.eyes[2].zw;
        float2 p = a, near = a;
        float d = 1e4;
        for (int k = 1; k <= 8; k++) {
            float t = float(k) / 8.;
            float2 n = mix(mix(a, b, t), mix(b, c, t), t), e = n - p;
            float2 at = p + e * clamp(dot(q - p, e) / max(dot(e, e), 1e-5), 0., 1.);
            float l = length(q - at);
            if (l < d) { d = l; near = at; }
            p = n;
        }
        return float3(d - lid.w, (q - near) / lid.w);
    }

    float3 encode(float3 c) {
        return select(1.055 * pow(max(c, 0.), float3(1. / 2.4)) - .055, 12.92 * c, c <= .0031308);
    }

    fragment float4 gusFragment(Point in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                                texture2d<float> paint [[texture(0)]], depth2d<float> shadow [[texture(1)]]) {
        constexpr sampler smooth(filter::linear, mip_filter::linear, max_anisotropy(8), address::clamp_to_edge);
        float3 w = in.world, n = normalize(in.normal), v = normalize(u.eye.xyz - w), ground = u.ground.rgb, alb, col;
        float2 pixel = in.position.xy;
        float contact = u.misc.y;
        bool isGus = u.misc.w > .5;
        float rough = .55, ao = 1., f0 = .04, sheen = .2, gloss = 0.;
        float3 painted = paint.sample(smooth, float2(in.paint.x, 1. - in.paint.y)).rgb;
        float blur = max(fwidth(in.paint.x) + fwidth(in.paint.y), .2) * .6;

        if (u.misc.w > 1.5) {
            float s = 1. - lit(w, n, .035, pixel, shadow, u);
            float2 q = abs(w.xz) - float2(.98, .68);
            float a = s * .5 + .42 * exp(-length(max(q, 0.)) * 6.);
            a += .5 * exp(-max(length((w.xz - u.gus.xz) * float2(1., 1.1)) - .5, 0.) * 7.) * exp(-u.gus.y * 4.);
            a *= smoothstep(5.5, 2.5, length(w.xz));
            col = ground * (1. - min(a, .92) * float3(.62, .68, .5));
        } else {
            if (!isGus) {
                alb = painted;
                float top = smoothstep(.3, .9, n.y);
                if (u.slab.x > 1.5) {
                    ao *= 1. - .6 * contact * top * smoothstep(1.2, .5, length((w.xz - u.gus.xz) * float2(1., 1.12)));
                } else {
                    ao *= 1. - .6 * top;
                }
                ao *= mix(u.slab.x < .5 ? .6 : .5, 1., smoothstep(0., .3, in.paint.y));
            } else {
                alb = float3(.716, .0823, .0194) * .9;  // #DC5126
                rough = .42; sheen = .14;
                ao *= mix(1., mix(.42, 1., smoothstep(0., .5, in.height)), contact);
                ao *= mix(.62, 1., smoothstep(-1., .3, n.y));
                if (in.front > 0.) {
                    float3 e0 = eyeAt(in.paint, 0, u), e1 = eyeAt(in.paint, 1, u), e = e0.x < e1.x ? e0 : e1;
                    float m = smoothstep(blur, -blur, e.x);
                    alb *= 1. - .22 * smoothstep(5., 0., e.x) * (1. - m);
                    alb = mix(alb, float3(.0232, .0086, .006), m);  // #2A1712
                    rough = mix(rough, .1, m); sheen *= 1. - m; f0 = mix(.03, .06, m); gloss = m;
                    n = normalize(n + m * .75 * float3(e.y, -e.z, 0.));
                }
            }
            float nl = dot(n, SUN), s = lit(w, n, .02, pixel, shadow, u);
            float dif = clamp((nl + .3) / 1.3, 0., 1.) * mix(1., s, smoothstep(-.3, .15, nl));
            float3 amb = mix(ground * .5, mix(float3(1), ground, .3) * .86, n.y * .5 + .5) * ao;
            col = alb * (amb * .74 + float3(1.02, 1., .97) * dif * .86 * mix(1., ao, .45));
            if (isGus) col += alb * float3(.3, .1, .05) * (1. - dif) * ao;
            float nv = max(dot(n, v), 0.), fr = pow(1. - nv, 5.);
            float3 mirror = studio(reflect(-v, n), rough, ground);
            col += mix(mirror, max(mirror - .8, 0.) * 1.3, gloss) * (f0 + (1. - f0) * fr * (1. - rough) * .5) * ao * mix(.45, 1., s);
            col += sheen * pow(1. - nv, 3.) * mix(ground, float3(1), .4) * ao * .6;
            col = mix(col, .72 + .28 * tanh((col - .72) / .28), step(.72, col));
        }
        return float4(encode(col) + (noise(pixel + 7.) - .5) / 255., 1.);
    }
    """
}
