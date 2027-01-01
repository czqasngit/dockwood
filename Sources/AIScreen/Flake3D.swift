import simd
import SpriteKit

/// Turns a flat crystal texture into a solid plate that can face any direction.
/// The shader projects each pixel back onto the rotated plate, stacks a few layers for thickness and lights the result.
enum Flake3D {
    static let shader = make(source)
    /// Thin and opaque: keeps the texture's own colours and shows a darker underside
    static let leafShader = make(source
        .replacingOccurrences(of: "0.044 - 0.022", with: "0.014 - 0.007")
        .replacingOccurrences(of: "mix(vec3(0.66, 0.79, 0.97), vec3(1.0), light) + t.a * glint * 0.3", with: "(facing > 0.0 ? 1.0 : 0.86) * mix(0.55, 1.08, light)")
        .replacingOccurrences(of: "t.a * mix(vec3(0.62, 0.75, 0.93), vec3(0.84, 0.92, 1.0), diffuse)", with: "t.rgb * 0.72"))

    private static let source = """
        void main() {
            vec3 U = a_u, V = a_v;
            vec3 N = cross(U, V);
            float facing = N.z < 0.0 ? -1.0 : 1.0;
            float nz = facing * max(abs(N.z), 0.1);
            vec2 p = v_tex_coord * 2.0 - 1.0;
            vec3 L = normalize(vec3(-0.45, 0.7, 0.62));
            vec3 F = N * facing;
            float diffuse = max(dot(F, L), 0.0);
            float glint = pow(max(dot(F, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0), 40.0);
            vec2 bevel = vec2(dot(U, L), dot(V, L)) * 0.014;
            vec4 sum = vec4(0.0);
            // Split the plate into the direction that keeps its length on screen and the one that is foreshortened.
            // This stays well behaved even when the plate is seen edge-on.
            float s = length(N.xy);
            vec2 e = s > 0.001 ? N.xy / s : vec2(1.0, 0.0);
            vec3 major = vec3(-e.y, e.x, 0.0);
            vec3 minor = vec3(e * N.z, -s);
            for (int i = 0; i < 5; i++) {
                float h = (0.044 - 0.022 * float(i)) * facing;
                float m = (dot(p, e) - h * s) / nz;
                // Mild perspective: the near side of the plate looks larger
                vec2 q = p / (1.0 + 0.2 * clamp(-m * s, -1.0, 1.0));
                m = (dot(q, e) - h * s) / nz;
                vec3 P = major * dot(q, major.xy) + minor * m;
                vec2 ab = vec2(dot(P, U), dot(P, V));
                vec2 uv = ab * 0.5 + 0.5;
                float inside = step(max(abs(ab.x), abs(ab.y)), 1.0);
                vec4 t = texture2D(u_texture, uv) * inside;
                vec3 c;
                if (i == 0) {
                    float edge = texture2D(u_texture, uv - bevel).a - texture2D(u_texture, uv + bevel).a;
                    float light = clamp(0.74 + 0.3 * diffuse + 0.3 * edge, 0.5, 1.0);
                    c = t.rgb * mix(vec3(0.66, 0.79, 0.97), vec3(1.0), light) + t.a * glint * 0.3;
                } else {
                    c = t.a * mix(vec3(0.62, 0.75, 0.93), vec3(0.84, 0.92, 1.0), diffuse);
                }
                sum += vec4(min(c, vec3(t.a)), t.a) * (1.0 - sum.a);
            }
            gl_FragColor = sum * v_color_mix.a;
        }
        """

    private static func make(_ source: String) -> SKShader {
        let s = SKShader(source: source)
        s.attributes = [SKAttribute(name: "a_u", type: .vectorFloat3), SKAttribute(name: "a_v", type: .vectorFloat3)]
        return s
    }

    static func orient(_ n: SKSpriteNode, _ q: simd_quatf) {
        n.setValue(SKAttributeValue(vectorFloat3: q.act([1, 0, 0])), forAttribute: "a_u")
        n.setValue(SKAttributeValue(vectorFloat3: q.act([0, 1, 0])), forAttribute: "a_v")
    }

    /// Most flakes rock and turn while keeping their face readable; a few somersault all the way round
    struct Tumble {
        private var rock = Double.random(in: 0...(2 * .pi)), lean = Double.random(in: 0...(2 * .pi)), roll = Double.random(in: 0...(2 * .pi))
        private let rockRate, leanRate, rollRate: Double
        private let base = Double.random(in: 0.45...0.8), somersault = Double.random(in: 0...1) < 0.12

        init(speed: Double) {
            func rate(_ r: ClosedRange<Double>) -> Double { .random(in: r) * speed * (Bool.random() ? 1 : -1) }
            rockRate = rate(0.6...1.6); leanRate = rate(0.15...0.7); rollRate = rate(0.2...0.9)
        }

        mutating func advance(_ dt: Double) { rock += rockRate * dt; lean += leanRate * dt; roll += rollRate * dt }

        var orientation: simd_quatf {
            let tilt = somersault ? rock : base + 0.35 * sin(rock)
            return simd_quatf(angle: Float(tilt), axis: [Float(cos(lean)), Float(sin(lean)), 0]) * simd_quatf(angle: Float(roll), axis: [0, 0, 1])
        }
    }
}
