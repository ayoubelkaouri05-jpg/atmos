// ATMOS — moteur de rendu hors ligne des ciels (nuages volumetriques, marche de rayons).
// gcc -O3 -march=native -ffast-math -fopenmp sky.c -o sky -lm
// Usage : ./sky <scene> <dark|light> <largeur> <hauteur> <sortie.ppm>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
typedef struct { float x, y, z; } v3;
static inline v3 V(float x, float y, float z) { v3 r = {x, y, z}; return r; }
static inline v3 add(v3 a, v3 b) { return V(a.x+b.x, a.y+b.y, a.z+b.z); }
static inline v3 mul(v3 a, float s) { return V(a.x*s, a.y*s, a.z*s); }
static inline float dot(v3 a, v3 b) { return a.x*b.x + a.y*b.y + a.z*b.z; }
static inline v3 norm(v3 a) { return mul(a, 1.f/sqrtf(dot(a, a))); }
static inline v3 mix3(v3 a, v3 b, float t) { return add(mul(a, 1-t), mul(b, t)); }
static inline float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static inline float sstep(float a, float b, float x) { float t = clampf((x-a)/(b-a), 0, 1); return t*t*(3-2*t); }
static inline float remap(float x, float a, float b, float c, float d) { return c + (x-a)/(b-a)*(d-c); }
static inline uint32_t hash3(int x, int y, int z) {
  uint32_t h = (uint32_t)x*374761393u + (uint32_t)y*668265263u + (uint32_t)z*2147483647u;
  h = (h ^ (h >> 13)) * 1274126177u; h ^= h >> 16; h *= 2246822519u; return h ^ (h >> 13);
}
static inline float h01(int x, int y, int z) { return (hash3(x, y, z) & 0xffffff) / 16777215.f; }
static inline int wrap(int a, int n) { a %= n; return a < 0 ? a + n : a; }
static float grad(int x, int y, int z, int n, float fx, float fy, float fz) {
  uint32_t h = hash3(wrap(x, n), wrap(y, n), wrap(z, n)) & 15;
  float u = h < 8 ? fx : fy, v = h < 4 ? fy : (h == 12 || h == 14) ? fx : fz;
  return ((h & 1) ? -u : u) + ((h & 2) ? -v : v);
}
static float perlin(float x, float y, float z, int n) {
  int xi = floorf(x), yi = floorf(y), zi = floorf(z); float fx = x-xi, fy = y-yi, fz = z-zi;
#define F(t) ((t)*(t)*(t)*((t)*((t)*6-15)+10))
  float u = F(fx), v = F(fy), w = F(fz), c[8];
  for (int i = 0; i < 8; i++) { int a = i&1, b = (i>>1)&1, d = i>>2; c[i] = grad(xi+a, yi+b, zi+d, n, fx-a, fy-b, fz-d); }
  float x0 = c[0]+u*(c[1]-c[0]), x1 = c[2]+u*(c[3]-c[2]), x2 = c[4]+u*(c[5]-c[4]), x3 = c[6]+u*(c[7]-c[6]);
  float y0 = x0+v*(x1-x0), y1 = x2+v*(x3-x2); return y0+w*(y1-y0);
}
static float worley(float x, float y, float z, int n) {
  int xi = floorf(x), yi = floorf(y), zi = floorf(z); float best = 9;
  for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
    int cx = wrap(xi+i, n), cy = wrap(yi+j, n), cz = wrap(zi+k, n);
    float dx = xi+i+h01(cx, cy, cz)-x, dy = yi+j+h01(cx+91, cy, cz)-y, dz = zi+k+h01(cx, cy+57, cz)-z;
    float d = dx*dx+dy*dy+dz*dz; if (d < best) best = d; }
  return 1 - clampf(sqrtf(best), 0, 1);
}
#define N 128
#define M 48
static float *base, *det;
static void bake(void) {
  base = malloc(sizeof(float)*N*N*N); det = malloc(sizeof(float)*M*M*M);
#pragma omp parallel for
  for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
    float x = i/(float)N, y = j/(float)N, z = k/(float)N, p = 0, a = .5f; int f = 4;
    for (int o = 0; o < 5; o++) { p += a*perlin(x*f, y*f, z*f, f); a *= .5f; f *= 2; }
    p = clampf(p*.95f+.5f, 0, 1);
    float w = .625f*worley(x*4, y*4, z*4, 4)+.25f*worley(x*8, y*8, z*8, 8)+.125f*worley(x*16, y*16, z*16, 16);
    base[(k*N+j)*N+i] = clampf(remap(p, w*0.f-(1-w)*.55f, 1, 0, 1), 0, 1)*.55f + p*w*.75f;
  }
#pragma omp parallel for
  for (int k = 0; k < M; k++) for (int j = 0; j < M; j++) for (int i = 0; i < M; i++) {
    float x = i/(float)M, y = j/(float)M, z = k/(float)M;
    det[(k*M+j)*M+i] = .6f*worley(x*4, y*4, z*4, 4)+.28f*worley(x*8, y*8, z*8, 8)+.12f*worley(x*16, y*16, z*16, 16);
  }
}
static inline float tex(const float *t, int n, float x, float y, float z) {
  x -= floorf(x); y -= floorf(y); z -= floorf(z); x *= n; y *= n; z *= n;
  int i = (int)x % n, j = (int)y % n, k = (int)z % n, i1 = (i+1)%n, j1 = (j+1)%n, k1 = (k+1)%n;
  float u = x-(int)x, v = y-(int)y, w = z-(int)z;
#define T(a,b,c) t[((c)*n+(b))*n+(a)]
  float a = T(i,j,k)+u*(T(i1,j,k)-T(i,j,k)), b = T(i,j1,k)+u*(T(i1,j1,k)-T(i,j1,k));
  float c = T(i,j,k1)+u*(T(i1,j,k1)-T(i,j,k1)), d = T(i,j1,k1)+u*(T(i1,j1,k1)-T(i,j1,k1));
  float e = a+v*(b-a), f = c+v*(d-c); return e+w*(f-e);
}
typedef struct {
  const char *name; float cover, dens, bottom, top, scale; v3 sun; float sunI, amb;
  float zen, hor;            // luminances du ciel au zenith et a l'horizon
  float cirrus, stars, haze, shafts, flash, sx, sz, tint, disc;
} Scene;
static const Scene S[] = {
 //  nom            cover dens bas  haut  ech   soleil            sunI amb   zen   hor   cir  st  haze shaft flash sx sz tint disc
 {"clear-day",      .0f,  .5f, 2.2f,3.2f, 9.f, {-.10f,.10f,.98f}, .70f,.50f, .085f,.56f, .60f,0,  .20f,0,   0,  3.1f,1.7f, .80f, 0},
 {"clear-night",    .0f,  .5f, 2.2f,3.2f, 9.f, { .50f,.06f,.86f}, .30f,.05f, .030f,.270f,.26f,1,  .20f,0,   0,  6.3f,4.1f, .74f, 0},
 {"partly-day",     .50f, 2.6f,1.5f,3.2f, 4.6f,{-.55f,.34f,.76f}, 3.0f,.30f, .075f,.50f, .30f,0,  .16f,0,   0,  1.9f,8.2f, .50f, 0},
 {"partly-night",   .49f, 2.6f,1.5f,3.2f, 4.6f,{ .36f,.52f,.77f}, .95f,.05f, .020f,.150f,.10f,1,  .16f,0,   0,  7.7f,2.9f, .60f, 0},
 {"cloudy",         .63f, 2.6f,1.1f,2.7f, 3.9f,{-.30f,.50f,.81f}, 2.2f,.46f, .120f,.44f, 0,   0,  .22f,0,   0,  4.6f,6.1f, .28f, 0},
 {"fog",            .52f, 1.0f,.9f, 2.0f, 5.f, {-.15f,.22f,.96f}, 1.5f,.40f, .150f,.56f, 0,   0,  .92f,0,   0,  9.1f,6.6f, .20f, 0},
 {"rain",           .60f, 3.0f,.85f,2.5f, 3.6f,{ .28f,.40f,.87f}, 3.0f,.52f, .090f,.44f, 0,   0,  .24f,.70f,0,  1.3f,5.7f, .55f, 0},
 {"snow",           .66f, 1.7f,1.0f,2.5f, 4.2f,{-.20f,.50f,.84f}, 2.1f,.62f, .180f,.58f, 0,   0,  .42f,.35f,0,  5.3f,9.4f, .24f, 0},
 {"storm",          .62f, 3.4f,.85f,3.6f, 3.7f,{ .30f,.24f,.92f}, 2.4f,.36f, .050f,.34f, 0,   0,  .20f,.65f,1,  6.4f,3.6f, .66f, 0},
};
static const Scene *sc; static v3 sunDir; static v3 flashPos;
static float density(v3 p, int hi) {
  float h = (p.y-sc->bottom)/(sc->top-sc->bottom); if (h < 0 || h > 1) return 0;
  float s = 1.f/sc->scale, n = tex(base, N, p.x*s+sc->sx, p.y*s*1.25f, p.z*s+sc->sz);
  float w = tex(base, N, p.x*s*.23f+sc->sz, .37f, p.z*s*.23f+sc->sx);
  float cov = clampf(sc->cover+(w-.42f)*.75f, 0, 1);
  float prof = sstep(0, .12f, h)*(1-sstep(.45f, 1, h));
  float d = remap(n*(.55f+.45f*prof)+.18f*prof, 1-cov, 1, 0, 1); if (d <= 0) return 0; d *= prof;
  if (hi) { float e = tex(det, M, p.x*s*4.3f, p.y*s*4.3f, p.z*s*4.3f); e = h < .3f ? e*(.4f+2*h) : e; d = remap(d, e*.42f, 1, 0, 1); }
  return clampf(d, 0, 1)*sc->dens;
}
static inline float hg(float c, float g) { return .0796f*(1-g*g)/powf(1+g*g-2*g*c, 1.5f); }
static float skyL(v3 d, float *disc) {
  float y = clampf(d.y, 0, 1), L = sc->zen+(sc->hor-sc->zen)*powf(1-y, 4.2f), c = clampf(dot(d, sunDir), 0, 1);
  if (sc->sunI > .8f) L += .30f*powf(c, 10)*sc->hor+.35f*powf(c, 90)*sc->hor;
  else L += .10f*powf(c, 8)*sc->hor;
  *disc = sc->disc*sstep(.99945f, .99965f, c); return L;
}
static v3 hexv(uint32_t h) { return V(((h>>16)&255)/255.f, ((h>>8)&255)/255.f, (h&255)/255.f); }
static v3 ramp(float t, int light, float tint) {  // etalonnage : tout passe par la palette ATMOS
  static const float px[6] = {0, .16f, .36f, .58f, .80f, 1};
  // Encre profonde, petrole, ardoise, brume, papier mineral.
  v3 dn[6] = {hexv(0x0B1016), hexv(0x151C23), hexv(0x2C3840), hexv(0x66747C), hexv(0xB4B9B7), hexv(0xE6E1D7)};
  v3 db[6] = {hexv(0x090F16), hexv(0x111923), hexv(0x253746), hexv(0x607785), hexv(0xB0B8B8), hexv(0xE8E2D6)};
  v3 ln[6] = {hexv(0x98A19F), hexv(0xABB0AC), hexv(0xBDBEB8), hexv(0xD0CCC2), hexv(0xE0DCD2), hexv(0xF3F0E9)};
  v3 lb[6] = {hexv(0x879AA3), hexv(0x9EACB0), hexv(0xB5BCBA), hexv(0xCDCBC2), hexv(0xE0DCD2), hexv(0xF3F0E9)};
  t = clampf(t, 0, 1); int i = 0; while (i < 4 && t > px[i+1]) i++;
  float u = (t-px[i])/(px[i+1]-px[i]);
  return light ? mix3(mix3(ln[i], ln[i+1], u), mix3(lb[i], lb[i+1], u), tint)
               : mix3(mix3(dn[i], dn[i+1], u), mix3(db[i], db[i+1], u), tint);
}
int main(int ac, char **av) {
  if (ac < 6) return 1; int light = !strcmp(av[2], "light"), W = atoi(av[3]), H = atoi(av[4]);
  for (unsigned i = 0; i < sizeof S/sizeof *S; i++) if (!strcmp(S[i].name, av[1])) sc = &S[i];
  if (!sc) return 2; bake(); sunDir = norm(sc->sun);
  float asp = W/(float)H, pitch = asp > .8f ? .34f : .47f, fov = asp > .8f ? .62f : .88f;
  flashPos = V(1.0f, 1.9f, 3.6f);
  v3 fw = V(0, sinf(pitch), cosf(pitch)), up = V(0, cosf(pitch), -sinf(pitch));
  uint8_t *out = malloc(W*H*3);
#pragma omp parallel for schedule(dynamic, 8)
  for (int j = 0; j < H; j++) for (int i = 0; i < W; i++) {
    float u = (2*(i+.5f)/W-1)*asp, v = 1-2*(j+.5f)/H;
    v3 d = norm(add(add(mul(V(1,0,0), u*fov), mul(up, v*fov)), fw));
    float sea = 0; if (d.y < 0) {
      float ds = .02f/(-d.y+.0015f), wx = d.x*ds*6, wz = ds*6;
      float r1 = tex(base, N, wx*.9f, .3f, wz*.9f)-.42f, r2 = tex(base, N, wx*3.1f+.4f, .7f, wz*3.7f)-.42f;
      float am = clampf(-d.y*3.2f, 0, .22f); sea = clampf(.30f-d.y*1.0f, 0, .62f); d.y = -d.y+(r1+.7f*r2)*am+.01f; d.x += r2*am*.35f; if (d.y < .004f) d.y = .004f; d = norm(d); }
    float dy = d.y < .012f ? .012f : d.y; v3 dc = norm(V(d.x, dy, d.z)); float disc, L = skyL(d, &disc);
    if (sc->cirrus > 0) {
      float t = 9.f/dc.y; if (t < 160) { float x = dc.x*t*.030f, z = dc.z*t*.030f;
        float wx = tex(base, N, x*.5f+.3f, .2f, z*.4f), a = tex(base, N, x*.55f+wx*.35f, .6f, z*2.1f+x*.9f+wx*.5f)*tex(base, N, x*.31f+.7f, .1f, z*.42f+.4f);
        float c = sstep(.10f, .46f, a)*sc->cirrus*sstep(160, 40, t), g = powf(clampf(dot(d, sunDir), 0, 1), 4);
        L += c*(sc->hor*(.42f+.55f*g)); } }
    float star = 0;
    if (sc->stars > 0 && d.y > 0) {
      float px = i*1170.f/W, py = j*1170.f/W; int cx = px/9, cy = py/9; float r = h01(cx, cy, 7);
      float band = powf(tex(base, N, d.x*.35f+.2f, d.y*.35f, .5f), 2);
      if (r > .955f-.10f*band) { float sx = (cx+.2f+.6f*h01(cx, cy, 8))*9, sy = (cy+.2f+.6f*h01(cx, cy, 9))*9, m = powf(h01(cx, cy, 10), 5);
        float q = (px-sx)*(px-sx)+(py-sy)*(py-sy); star = (.34f+.66f*m)*expf(-q/(.9f+2.2f*m))*sc->stars*sstep(.02f, .4f, d.y); }
      L += .030f*band*sc->stars; }
    float T = 1, C = 0, t0 = sc->bottom/dc.y, t1 = sc->top/dc.y; t1 = fminf(t1, t0+16); 
    if (sc->cover > 0 && t0 < 70) {
      int n = 120; float dt = (t1-t0)/n, t = t0+dt*h01(i, j, 3); float cs = dot(dc, sunDir);
      float ph = .62f*hg(cs, .55f)+.38f*hg(cs, -.15f); ph = ph*7+.16f;
      for (int s = 0; s < n && T > .015f; s++, t += dt) {
        v3 p = mul(dc, t); float r = density(p, 1); if (r <= .002f) continue;
        float od = 0, st = .10f; v3 q = p; for (int l = 0; l < 6; l++) { q = add(q, mul(sunDir, st)); od += density(q, l < 2)*st; st *= 1.55f; }
        float beer = fmaxf(expf(-od*3.4f), .32f*expf(-od*.85f)), pw = 1-expf(-r*2.6f-.35f);
        float h = (p.y-sc->bottom)/(sc->top-sc->bottom), ao = expf(-1.15f*(density(add(p, V(0,.16f,0)), 0)*.45f+density(add(p, V(0,.42f,0)), 0)*.55f)), Li = sc->sunI*beer*pw*ph+sc->amb*(.16f+1.05f*ao*(.55f+.6f*h));
        if (sc->flash > 0) { v3 e = add(p, mul(flashPos, -1)); float q2 = dot(e, e); Li += 1.5f*expf(-q2*2.2f)+.50f*expf(-q2*.30f); }
        float a = 1-expf(-r*dt*3.1f), far = 1-expf(-t*.030f); Li = Li*(1-far)+sc->hor*.86f*far; C += T*a*Li; T *= 1-a; } }
    L = C+T*L+(T*T*disc*.55f); star *= T*T;
    float el = clampf(d.y, 0, 1);
    if (sc->shafts > 0) { float az = atan2f(d.x, d.z), k = tex(base, N, az*.9f+el*.22f+.1f, .3f, .7f)*1.5f, k2 = tex(base, N, az*5+el*1.1f, .8f, .2f);
      float m = sstep(.42f, .03f, el)*sc->shafts*clampf(k*.9f+(k2-.4f)*.35f, 0, 1); L = L*(1-m*.72f)+m*.72f*sc->hor*(.42f+.35f*k2); }
    if (sc->haze > 0) { float hz = sc->haze*powf(1-el, sc->haze > .8f ? 2.0f : 7.f);
      float hv = sc->haze > .8f ? .82f+.42f*(tex(base, N, d.x*.55f+.1f, el*1.9f+.2f, .4f)-.4f) : 1;
      float c = clampf(dot(d, sunDir), 0, 1); float hl = sc->hor*hv*(1+.32f*powf(c, 14)); L = L*(1-hz)+hl*hz; L += sc->haze > .8f ? disc*.16f : 0; }
    if (sea > 0) { L *= 1-sea; star = 0; }
    float t; if (light) { t = .10f+powf(clampf(L, 0, 4), .60f)*1.05f; t = t/(1+.14f*t); t += star*.35f; }
    else { float e = L*1.16f; t = e/(1+.62f*e); t = powf(t, .92f)+star; }
    float r = h01(i, j, 21)+h01(i, j, 22)-1; v3 c = ramp(t+r*.0055f, light, sc->tint);
    float vx = 2*(i+.5f)/W-1, vy = 2*(j+.5f)/H-1, vg = 1-(light ? .035f : .20f)*(vx*vx*.6f+vy*vy*.4f); c = mul(c, vg);
    uint8_t *o = out+(j*W+i)*3; o[0] = clampf(c.x*255+h01(i,j,31), 0, 255); o[1] = clampf(c.y*255+h01(i,j,32), 0, 255); o[2] = clampf(c.z*255+h01(i,j,33), 0, 255);
  }
  FILE *f = fopen(av[5], "wb"); fprintf(f, "P6\n%d %d\n255\n", W, H); fwrite(out, 3, W*H, f); fclose(f); return 0;
}
