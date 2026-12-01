"use client";

import { useEffect, useRef } from "react";

// Real-time smoke background, rendered on the GPU with WebGL.
// Layered noise ("domain-warped fbm") makes slow, curling smoke that rises
// and is lit red from above when the neon sign switches on.
// Falls back to a plain dark background if WebGL isn't available.

const VERT = `
attribute vec2 a_pos;
void main() { gl_Position = vec4(a_pos, 0.0, 1.0); }
`;

const FRAG = `
precision mediump float;
uniform vec2 u_res;
uniform float u_time;
uniform float u_glow;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  mat2 m = mat2(1.6, 1.2, -1.2, 1.6);
  for (int i = 0; i < 6; i++) {
    v += a * noise(p);
    p = m * p;
    a *= 0.5;
  }
  return v;
}

void main() {
  vec2 n = gl_FragCoord.xy / u_res;          // 0..1 screen position
  vec2 uv = gl_FragCoord.xy / u_res.y;       // aspect-correct
  float t = u_time * 0.035;

  vec2 p = uv * 1.5;
  p.y -= t * 1.4;                            // smoke rises

  vec2 q = vec2(fbm(p + vec2(0.0, t)), fbm(p + vec2(5.2, 1.3) - t));
  vec2 r = vec2(fbm(p + 3.0 * q + vec2(1.7, 9.2) + t * 0.6),
                fbm(p + 3.0 * q + vec2(8.3, 2.8) - t * 0.4));
  float f = fbm(p + 3.0 * r);

  float density = smoothstep(0.38, 0.95, f);
  density *= mix(1.0, 0.5, n.y);             // thicker near the floor

  // Red light from the neon sign near the top centre.
  vec2 d = (n - vec2(0.5, 0.80)) * vec2(u_res.x / u_res.y, 1.0);
  float glow = exp(-3.5 * dot(d, d)) * u_glow;

  vec3 smoke = mix(vec3(0.50, 0.51, 0.55), vec3(1.0, 0.16, 0.20), clamp(glow * 1.4, 0.0, 1.0));
  vec3 col = vec3(0.015, 0.015, 0.02) + smoke * density * 0.5;
  col += vec3(0.55, 0.03, 0.06) * glow * 0.10;

  // Vignette
  col *= 1.0 - 0.6 * pow(length(n - 0.5) * 1.35, 2.0);
  gl_FragColor = vec4(col, 1.0);
}
`;

// Matches the neon "switch on" flicker in globals.css (times in seconds).
function neonLevel(t: number): number {
  if (t < 0.45) return 0;
  if (t < 0.55) return 0.8;
  if (t < 0.7) return 0;
  if (t < 0.78) return 0.6;
  if (t < 0.95) return 0.1;
  if (t < 1.3) return 0.6 + (t - 0.95) * 1.1;
  return 1;
}

function compile(gl: WebGLRenderingContext, type: number, src: string) {
  const s = gl.createShader(type);
  if (!s) return null;
  gl.shaderSource(s, src);
  gl.compileShader(s);
  if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
    console.error("[smoke] shader error:", gl.getShaderInfoLog(s));
    gl.deleteShader(s);
    return null;
  }
  return s;
}

export function SmokeCanvas() {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = ref.current;
    if (!canvas) return;
    const gl = canvas.getContext("webgl", { antialias: false, alpha: false });
    if (!gl) return; // CSS fallback background shows instead

    const vs = compile(gl, gl.VERTEX_SHADER, VERT);
    const fs = compile(gl, gl.FRAGMENT_SHADER, FRAG);
    if (!vs || !fs) return;
    const prog = gl.createProgram()!;
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.linkProgram(prog);
    gl.useProgram(prog);

    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    const aPos = gl.getAttribLocation(prog, "a_pos");
    gl.enableVertexAttribArray(aPos);
    gl.vertexAttribPointer(aPos, 2, gl.FLOAT, false, 0, 0);

    const uRes = gl.getUniformLocation(prog, "u_res");
    const uTime = gl.getUniformLocation(prog, "u_time");
    const uGlow = gl.getUniformLocation(prog, "u_glow");

    // Smoke is soft, so render at half resolution and let CSS scale it up.
    // Keeps it smooth on phones and saves battery.
    const SCALE = 0.5;
    function resize() {
      if (!canvas || !gl) return;
      const w = Math.max(1, Math.floor(canvas.clientWidth * SCALE));
      const h = Math.max(1, Math.floor(canvas.clientHeight * SCALE));
      if (canvas.width !== w || canvas.height !== h) {
        canvas.width = w;
        canvas.height = h;
        gl.viewport(0, 0, w, h);
      }
    }

    const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const start = performance.now();
    let raf = 0;

    function draw(now: number) {
      if (!gl) return;
      resize();
      const t = (now - start) / 1000;
      gl.uniform2f(uRes, canvas!.width, canvas!.height);
      gl.uniform1f(uTime, reduceMotion ? 40 : t + 40);
      gl.uniform1f(uGlow, reduceMotion ? 1 : neonLevel(t));
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      if (!reduceMotion) raf = requestAnimationFrame(draw);
    }

    function onVisibility() {
      cancelAnimationFrame(raf);
      if (!document.hidden && !reduceMotion) raf = requestAnimationFrame(draw);
    }

    raf = requestAnimationFrame(draw);
    document.addEventListener("visibilitychange", onVisibility);
    window.addEventListener("resize", resize);
    return () => {
      cancelAnimationFrame(raf);
      document.removeEventListener("visibilitychange", onVisibility);
      window.removeEventListener("resize", resize);
      gl.deleteProgram(prog);
      gl.deleteShader(vs);
      gl.deleteShader(fs);
      gl.deleteBuffer(buf);
    };
  }, []);

  return (
    <div className="smoke-bg" aria-hidden="true">
      <canvas ref={ref} className="h-full w-full" />
    </div>
  );
}
