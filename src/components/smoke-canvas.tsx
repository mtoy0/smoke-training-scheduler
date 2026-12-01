"use client";

import { useEffect, useRef } from "react";

// Smoke background.
// - Desktop: real-time smoke drawn on the GPU (WebGL). Not interactive.
// - Phones, small screens, or anything without WebGL: plain CSS clouds.
// - If the GPU ever fails mid-way, it hides itself and the CSS clouds show.
// The red light from the neon sign is a separate CSS layer (.neon-light), not
// part of the shader: doing it in the shader caused artifacts on an AMD GPU.
// Everything here is pointer-events: none and sits behind the page.

const VERT = `
attribute vec2 a_pos;
void main() { gl_Position = vec4(a_pos, 0.0, 1.0); }
`;

const FRAG = `
// Full precision where supported; 16-bit "mediump" on some laptop GPUs is
// too coarse for this noise and shows up as solid blocks.
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
uniform vec2 u_res;
uniform float u_time;

// Sine-free hash (Dave Hoskins): stays accurate at low precision.
float hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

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
  vec2 n = gl_FragCoord.xy / u_res;
  vec2 uv = gl_FragCoord.xy / u_res.y;
  float t = u_time * 0.035;

  vec2 p = uv * 1.5;
  p.y -= t * 1.4; // smoke rises

  vec2 q = vec2(fbm(p + vec2(0.0, t)), fbm(p + vec2(5.2, 1.3) - t));
  vec2 r = vec2(fbm(p + 3.0 * q + vec2(1.7, 9.2) + t * 0.6),
                fbm(p + 3.0 * q + vec2(8.3, 2.8) - t * 0.4));
  float f = fbm(p + 3.0 * r);

  float density = smoothstep(0.38, 0.95, clamp(f, 0.0, 1.0));
  density *= mix(1.0, 0.5, n.y); // thicker near the floor

  vec3 col = vec3(0.015, 0.015, 0.02) + vec3(0.50, 0.51, 0.55) * density * 0.5;
  col *= 1.0 - 0.6 * pow(length(n - 0.5) * 1.35, 2.0); // vignette
  gl_FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
`;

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

    // Phones / tablets / small windows: keep the CSS clouds (reliable, light on battery).
    if (window.matchMedia("(pointer: coarse)").matches || window.innerWidth < 768) return;

    let gl: WebGLRenderingContext | null = null;
    try {
      gl = canvas.getContext("webgl", { antialias: false, alpha: false });
    } catch {
      gl = null;
    }
    if (!gl) return;

    const vs = compile(gl, gl.VERTEX_SHADER, VERT);
    const fs = compile(gl, gl.FRAGMENT_SHADER, FRAG);
    if (!vs || !fs) return;
    const prog = gl.createProgram();
    if (!prog) return;
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return;
    gl.useProgram(prog);

    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    const aPos = gl.getAttribLocation(prog, "a_pos");
    gl.enableVertexAttribArray(aPos);
    gl.vertexAttribPointer(aPos, 2, gl.FLOAT, false, 0, 0);
    const uRes = gl.getUniformLocation(prog, "u_res");
    const uTime = gl.getUniformLocation(prog, "u_time");

    // Smoke is soft: render at half resolution, CSS scales it up.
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
    let stopped = false;

    function stop() {
      stopped = true;
      cancelAnimationFrame(raf);
      canvas!.style.opacity = "0"; // CSS clouds underneath take over
    }

    function draw(now: number) {
      if (stopped || !gl) return;
      try {
        resize();
        gl.uniform2f(uRes, canvas!.width, canvas!.height);
        gl.uniform1f(uTime, (reduceMotion ? 0 : (now - start) / 1000) + 40);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      } catch (err) {
        console.error("[smoke] stopped:", err);
        stop();
        return;
      }
      if (!reduceMotion) raf = requestAnimationFrame(draw);
    }

    function onContextLost(e: Event) {
      e.preventDefault();
      stop();
    }
    function onVisibility() {
      cancelAnimationFrame(raf);
      if (!document.hidden && !reduceMotion && !stopped) raf = requestAnimationFrame(draw);
    }

    canvas.addEventListener("webglcontextlost", onContextLost);
    document.addEventListener("visibilitychange", onVisibility);
    window.addEventListener("resize", resize);
    raf = requestAnimationFrame(draw);
    canvas.style.opacity = "1";

    return () => {
      cancelAnimationFrame(raf);
      canvas.removeEventListener("webglcontextlost", onContextLost);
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
      {/* CSS clouds: always present underneath, visible when WebGL isn't used */}
      <div className="smoke-texture" />
      <div className="smoke-texture t2" />
      <div className="smoke-fade" />
      <div className="smoke-cloud c1" />
      <div className="smoke-cloud c2" />
      <div className="smoke-cloud c3" />
      <div className="smoke-cloud c4" />
      <canvas
        ref={ref}
        className="absolute inset-0 h-full w-full opacity-0 transition-opacity duration-700"
      />
      <div className="neon-light" />
    </div>
  );
}
