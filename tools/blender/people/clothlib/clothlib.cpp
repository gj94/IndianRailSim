// clothlib: the heavy parts of making garments for the passengers (tools/blender/people/clothes_*.py), called through
// ctypes from a background Blender. A build tool only: nothing of it goes into the game. gj94, same licence as the project.
//  * cloth: small-step XPBD. In-plane: warp, weft and shear of each triangle measured on the flat pattern (soft in shear,
//    as woven cloth is); bending: isometric hinges with a real bending stiffness; sewing, pins, body and self collision.
//  * a signed distance grid of the body and of the garments already on it
//  * half-edge collapse (vertices stay original ones, seams and borders stay seams and borders)
//  * rays (occlusion), nearest points (skin weights), rasterising into the atlas
#include <vector>
#include <cmath>
#include <cstring>
#include <algorithm>
#include <queue>
#include <iterator>
#include <cstdint>
#include <omp.h>
#define API extern "C" __declspec(dllexport)
struct V { float x, y, z; };
static inline V operator+(V a, V b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static inline V operator-(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static inline V operator*(V a, float s) { return {a.x * s, a.y * s, a.z * s}; }
static inline float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static inline float len(V a) { return sqrtf(dot(a, a)); }
static inline V unit(V a) { float l = len(a); return l > 1e-12f ? a * (1 / l) : V{0, 0, 1}; }
static inline float mn(float a, float b, float c) { return std::min(a, std::min(b, c)); }
static inline float mx(float a, float b, float c) { return std::max(a, std::max(b, c)); }

// ---------------------------------------------------------------- nearest point of a triangle; which = 0 face, 1..3 edge, 4..6 corner
static V nearest(V p, V a, V b, V c, float* bary, int* which) {
    V ab = b - a, ac = c - a, ap = p - a; float d1 = dot(ab, ap), d2 = dot(ac, ap);
    if (d1 <= 0 && d2 <= 0) { bary[0] = 1; bary[1] = bary[2] = 0; *which = 4; return a; }
    V bp = p - b; float d3 = dot(ab, bp), d4 = dot(ac, bp);
    if (d3 >= 0 && d4 <= d3) { bary[1] = 1; bary[0] = bary[2] = 0; *which = 5; return b; }
    float vc = d1 * d4 - d3 * d2;
    if (vc <= 0 && d1 >= 0 && d3 <= 0) { float v = d1 / (d1 - d3); bary[0] = 1 - v; bary[1] = v; bary[2] = 0; *which = 1; return a + ab * v; }
    V cp = p - c; float d5 = dot(ab, cp), d6 = dot(ac, cp);
    if (d6 >= 0 && d5 <= d6) { bary[2] = 1; bary[0] = bary[1] = 0; *which = 6; return c; }
    float vb = d5 * d2 - d1 * d6;
    if (vb <= 0 && d2 >= 0 && d6 <= 0) { float w = d2 / (d2 - d6); bary[0] = 1 - w; bary[1] = 0; bary[2] = w; *which = 3; return a + ac * w; }
    float va = d3 * d6 - d5 * d4;
    if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0) { float w = (d4 - d3) / ((d4 - d3) + (d5 - d6)); bary[0] = 0; bary[1] = 1 - w; bary[2] = w; *which = 2; return b + (c - b) * w; }
    float k = 1 / (va + vb + vc); bary[1] = vb * k; bary[2] = vc * k; bary[0] = 1 - bary[1] - bary[2]; *which = 0;
    return a + ab * bary[1] + ac * bary[2];
}

// ---------------------------------------------------------------- distance grid. sheet[t]: 1 = triangle of a cloth sheet (thin: beyond its own edge it is no wall)
API void sdf_build(int nv, const V* v, int nt, const int* t, const unsigned char* sheet, const float* o, float h, const int* n, float band, float inside, float* out) {
    int64_t N = (int64_t)n[0] * n[1] * n[2];
    std::vector<float> best(N, 1e9f), facing(N, 0.f);
    std::vector<uint8_t> neg(N, 0);
    std::vector<std::pair<uint64_t, int>> es; es.reserve(nt * 3);
    for (int i = 0; i < nt; i++) for (int k = 0; k < 3; k++) { uint64_t a = t[i * 3 + k], b = t[i * 3 + (k + 1) % 3]; if (a > b) std::swap(a, b); es.push_back({a << 32 | b, i * 3 + k}); }
    std::sort(es.begin(), es.end());
    std::vector<uint8_t> rim(nt * 3, 0), rimv(nv, 0);
    for (size_t i = 0; i < es.size();) { size_t j = i; while (j < es.size() && es[j].first == es[i].first) j++; if (j - i == 1) { rim[es[i].second] = 1; rimv[es[i].first >> 32] = 1; rimv[es[i].first & 0xffffffff] = 1; } i = j; }
    float reach = std::max(band, inside);
    int slabs = (n[2] + 7) / 8;
    #pragma omp parallel for schedule(dynamic, 1)
    for (int slab = 0; slab < slabs; slab++) {
        int z0 = slab * 8, z1 = std::min(n[2], slab * 8 + 8);
        for (int i = 0; i < nt; i++) {
            V a = v[t[i * 3]], b = v[t[i * 3 + 1]], c = v[t[i * 3 + 2]];
            int k0 = std::max(z0, (int)ceilf((mn(a.z, b.z, c.z) - reach - o[2]) / h)), k1 = std::min(z1 - 1, (int)floorf((mx(a.z, b.z, c.z) + reach - o[2]) / h));
            if (k0 > k1) continue;
            V nn = unit(cross(b - a, c - a));
            int i0 = std::max(0, (int)ceilf((mn(a.x, b.x, c.x) - reach - o[0]) / h)), i1 = std::min(n[0] - 1, (int)floorf((mx(a.x, b.x, c.x) + reach - o[0]) / h));
            int j0 = std::max(0, (int)ceilf((mn(a.y, b.y, c.y) - reach - o[1]) / h)), j1 = std::min(n[1] - 1, (int)floorf((mx(a.y, b.y, c.y) + reach - o[1]) / h));
            for (int k = k0; k <= k1; k++) for (int j = j0; j <= j1; j++) for (int q = i0; q <= i1; q++) {
                V p{o[0] + q * h, o[1] + j * h, o[2] + k * h}; float pl = dot(p - a, nn);
                int64_t id = ((int64_t)k * n[1] + j) * n[0] + q;
                if (fabsf(pl) > best[id] + 1e-5f) continue;
                float ba[3]; int w; V c0 = nearest(p, a, b, c, ba, &w); float dd = len(p - c0);
                if (dd > reach) continue;
                float face = dd > 1e-9f ? fabsf(pl) / dd : 1.f;
                if (dd < best[id] - 1e-5f || (dd < best[id] + 1e-5f && face > facing[id])) {
                    best[id] = std::min(best[id], dd); facing[id] = face; bool ne = pl < 0;
                    if (sheet && sheet[i]) {
                        if (w >= 1 && w <= 3 && rim[i * 3 + w - 1]) ne = false;
                        if (w >= 4 && rimv[t[i * 3 + w - 4]]) ne = false;
                        if (dd > inside) ne = false;
                    }
                    neg[id] = ne;
                }
            }
        }
    }
    // far cells: outside unless shut in
    std::vector<uint8_t> seen(N, 0); std::vector<int64_t> st;
    auto push = [&](int x, int y, int z) { if (x < 0 || y < 0 || z < 0 || x >= n[0] || y >= n[1] || z >= n[2]) return; int64_t id = ((int64_t)z * n[1] + y) * n[0] + x; if (seen[id] || (best[id] < 1e8f && neg[id])) return; seen[id] = 1; st.push_back(id); };
    for (int z = 0; z < n[2]; z++) for (int y = 0; y < n[1]; y++) { push(0, y, z); push(n[0] - 1, y, z); }
    for (int z = 0; z < n[2]; z++) for (int x = 0; x < n[0]; x++) { push(x, 0, z); push(x, n[1] - 1, z); }
    while (!st.empty()) { int64_t id = st.back(); st.pop_back(); int x = (int)(id % n[0]), y = (int)((id / n[0]) % n[1]), z = (int)(id / ((int64_t)n[0] * n[1])); push(x + 1, y, z); push(x - 1, y, z); push(x, y + 1, z); push(x, y - 1, z); push(x, y, z + 1); push(x, y, z - 1); }
    for (int64_t i = 0; i < N; i++) out[i] = best[i] < 1e8f ? (neg[i] ? -best[i] : best[i]) : (seen[i] ? reach : -reach);
}
struct Grid { const float* d; float o[3], h; int n[3]; };
static inline bool sample(const Grid& g, V p, float& d, V& gr) {
    float x = (p.x - g.o[0]) / g.h, y = (p.y - g.o[1]) / g.h, z = (p.z - g.o[2]) / g.h;
    if (!(x >= 0 && y >= 0 && z >= 0 && x < g.n[0] - 1 && y < g.n[1] - 1 && z < g.n[2] - 1)) return false;
    int i = (int)x, j = (int)y, k = (int)z; float a = x - i, b = y - j, c = z - k;
    const float* q = g.d + ((int64_t)k * g.n[1] + j) * g.n[0] + i; int64_t Y = g.n[0], Z = (int64_t)g.n[0] * g.n[1];
    float c000 = q[0], c100 = q[1], c010 = q[Y], c110 = q[Y + 1], c001 = q[Z], c101 = q[Z + 1], c011 = q[Z + Y], c111 = q[Z + Y + 1];
    float x00 = c000 + (c100 - c000) * a, x10 = c010 + (c110 - c010) * a, x01 = c001 + (c101 - c001) * a, x11 = c011 + (c111 - c011) * a;
    float y0 = x00 + (x10 - x00) * b, y1 = x01 + (x11 - x01) * b; d = y0 + (y1 - y0) * c;
    gr.z = (y1 - y0); gr.y = (x10 - x00) * (1 - c) + (x11 - x01) * c;
    gr.x = ((c100 - c000) * (1 - b) + (c110 - c010) * b) * (1 - c) + ((c101 - c001) * (1 - b) + (c111 - c011) * b) * c;
    return true;
}
API void sdf_sample(const float* d, const float* o, float h, const int* n, int np, const V* p, float* out, V* grad) {
    Grid g{d, {o[0], o[1], o[2]}, h, {n[0], n[1], n[2]}};
    #pragma omp parallel for
    for (int i = 0; i < np; i++) { float q = 1; V gr{0, 0, 0}; if (!sample(g, p[i], q, gr)) q = 1; out[i] = q; if (grad) grad[i] = unit(gr); }
}

// ---------------------------------------------------------------- cloth
static void colour(int nv, int nc, int k, const int* c, std::vector<int>& order, std::vector<int>& start) {
    std::vector<uint64_t> used(nv, 0); std::vector<int> col(nc); int most = 0;
    for (int i = 0; i < nc; i++) { uint64_t u = 0; for (int j = 0; j < k; j++) u |= used[c[i * k + j]]; int b = 0; while (b < 63 && (u >> b & 1)) b++; col[i] = b; for (int j = 0; j < k; j++) used[c[i * k + j]] |= 1ull << b; most = std::max(most, b); }
    start.assign(most + 2, 0); for (int i = 0; i < nc; i++) start[col[i] + 1]++; for (int i = 0; i <= most; i++) start[i + 1] += start[i];
    order.resize(nc); std::vector<int> at(start.begin(), start.end() - 1); for (int i = 0; i < nc; i++) order[at[col[i]]++] = i;
}
struct SimIn {
    int nv, nt, nh, nd, np;
    V *x, *vel; const float* w;
    const int* tri; const float* dm; const float* area; const float* kst;   // dm: inverse of the pattern's edges (row by row), kst: N/m along u, v and in shear
    const int* hinge; const float* hc; const float* hk; const float* hr;     // 4 vertices, 4 coefficients, stiffness, the fold it has at rest (creased cloth)
    const int* dist; const float* rest; const float* dcomp; const unsigned char* dkind; // kind 0 both ways, 1 only when too long
    const int* pin; const V* target; const float* pcomp;
    const float* sdf; const float* so; const int* sn; const float* thick;    // thick: stand-off of each vertex
    float sh, mu, self_r; int self_every;
    float dt; int steps; float damp; float gx, gy, gz; float vmax; float floor_z; int threads;
};
API float cloth_run(SimIn* s) {
    int nv = s->nv; V* x = s->x; V* vel = s->vel; const float* w = s->w; float dt = s->dt, idt2 = 1 / (dt * dt);
    if (s->threads > 0) omp_set_num_threads(s->threads);
    std::vector<V> p(nv), corr(nv); std::vector<int> to, ts, ho, hs, dord, ds;
    colour(nv, s->nt, 3, s->tri, to, ts); colour(nv, s->nh, 4, s->hinge, ho, hs); colour(nv, s->nd, 2, s->dist, dord, ds);
    Grid g{s->sdf, {0, 0, 0}, s->sh, {0, 0, 0}}; if (s->sdf) for (int i = 0; i < 3; i++) { g.o[i] = s->so[i]; g.n[i] = s->sn[i]; }
    std::vector<int> nbs, nbn; float R = s->self_r * 1.5f; const int K = 40;
    if (s->self_r > 0) { nbs.assign((size_t)nv * K, -1); nbn.assign(nv, 0); }
    // vertices joined on the pattern never push each other apart further than they are on the pattern
    std::vector<std::vector<int>> ring; std::vector<std::vector<float>> ringd;
    if (s->self_r > 0) {
        ring.resize(nv); ringd.resize(nv);
        for (int i = 0; i < s->nt; i++) {
            const float* m = s->dm + i * 4; float det = m[0] * m[3] - m[1] * m[2];
            float u1 = m[3] / det, u2 = -m[1] / det, v1 = -m[2] / det, v2 = m[0] / det;
            const int* t = s->tri + i * 3; auto add = [&](int a, int b, float d) { ring[a].push_back(b); ringd[a].push_back(d); ring[b].push_back(a); ringd[b].push_back(d); };
            add(t[0], t[1], sqrtf(u1 * u1 + v1 * v1)); add(t[0], t[2], sqrtf(u2 * u2 + v2 * v2)); add(t[1], t[2], sqrtf((u1 - u2) * (u1 - u2) + (v1 - v2) * (v1 - v2)));
        }
        std::vector<std::vector<int>> flat = ring;
        for (int i = 0; i < s->nd; i++) { int a = s->dist[i * 2], b = s->dist[i * 2 + 1]; ring[a].push_back(b); ringd[a].push_back(0); ring[b].push_back(a); ringd[b].push_back(0);
            for (int q : flat[b]) if (q != a) { ring[a].push_back(q); ringd[a].push_back(0); ring[q].push_back(a); ringd[q].push_back(0); }
            for (int q : flat[a]) if (q != b) { ring[b].push_back(q); ringd[b].push_back(0); ring[q].push_back(b); ringd[q].push_back(0); } }
    }
    int H = 1; while (H < nv * 2) H <<= 1; std::vector<int> count(H + 1), items(nv), hh(nv);
    auto hash = [&](int a, int b, int c) { return (int)(((unsigned)(a * 73856093) ^ (unsigned)(b * 19349663) ^ (unsigned)(c * 83492791)) & (unsigned)(H - 1)); };
    for (int step = 0; step < s->steps; step++) {
        float keep = expf(-s->damp * dt);
        if (s->self_r > 0 && step % s->self_every == 0) {
            std::fill(count.begin(), count.end(), 0);
            #pragma omp parallel for
            for (int i = 0; i < nv; i++) hh[i] = hash((int)floorf(x[i].x / R), (int)floorf(x[i].y / R), (int)floorf(x[i].z / R));
            for (int i = 0; i < nv; i++) count[hh[i] + 1]++; for (int i = 0; i < H; i++) count[i + 1] += count[i];
            std::vector<int> at(count.begin(), count.end() - 1); for (int i = 0; i < nv; i++) items[at[hh[i]]++] = i;
            #pragma omp parallel for schedule(dynamic, 512)
            for (int i = 0; i < nv; i++) {
                int a = (int)floorf(x[i].x / R), b = (int)floorf(x[i].y / R), c = (int)floorf(x[i].z / R), m = 0; int seen[27], ns = 0;
                for (int q = 0; q < 27; q++) { int h = hash(a + q % 3 - 1, b + q / 3 % 3 - 1, c + q / 9 - 1); bool dup = false; for (int z = 0; z < ns; z++) dup |= seen[z] == h; if (dup) continue; seen[ns++] = h;
                    for (int j = count[h]; j < count[h + 1] && m < K; j++) { int o = items[j]; if (o == i) continue; V d = x[i] - x[o]; if (dot(d, d) < R * R) nbs[(size_t)i * K + m++] = o; } }
                nbn[i] = m;
            }
        }
        V grav{s->gx, s->gy, s->gz};
        #pragma omp parallel for
        for (int i = 0; i < nv; i++) { p[i] = x[i]; if (w[i] <= 0) continue; vel[i] = vel[i] + grav * dt; float l = len(vel[i]); if (l > s->vmax) vel[i] = vel[i] * (s->vmax / l); x[i] = x[i] + vel[i] * dt; }
        for (int i = 0; i < s->np; i++) { int q = s->pin[i]; if (w[q] <= 0) continue; float a = s->pcomp[i] * idt2; x[q] = x[q] + (s->target[i] - x[q]) * (w[q] / (w[q] + a)); }
        for (size_t c = 0; c + 1 < ds.size(); c++) {
            int A = ds[c], B = ds[c + 1];
            #pragma omp parallel for if (B - A > 2000)
            for (int q = A; q < B; q++) { int i = dord[q], a = s->dist[i * 2], b = s->dist[i * 2 + 1]; V d = x[a] - x[b]; float l = len(d), C = l - s->rest[i]; if (s->dkind[i] == 1 && C < 0) continue; float W = w[a] + w[b]; if (W <= 0 || l < 1e-9f) continue; V n = d * (1 / l); float lam = -C / (W + s->dcomp[i] * idt2); x[a] = x[a] + n * (lam * w[a]); x[b] = x[b] - n * (lam * w[b]); }
        }
        for (size_t c = 0; c + 1 < ts.size(); c++) {
            int A0 = ts[c], B0 = ts[c + 1];
            #pragma omp parallel for if (B0 - A0 > 800)
            for (int q = A0; q < B0; q++) {
                int i = to[q]; const int* t = s->tri + i * 3; const float* m = s->dm + i * 4; float A = s->area[i]; const float* ks = s->kst + i * 3;
                float wa = w[t[0]], wb = w[t[1]], wc = w[t[2]];
                for (int e = 0; e < 3; e++) {
                    V d1 = x[t[1]] - x[t[0]], d2 = x[t[2]] - x[t[0]];
                    V U = d1 * m[0] + d2 * m[2], W2 = d1 * m[1] + d2 * m[3]; V g1, g2; float C;
                    if (e == 0) { float l = len(U); if (l < 1e-6f) continue; C = l - 1; V n = U * (1 / l); g1 = n * m[0]; g2 = n * m[2]; }
                    else if (e == 1) { float l = len(W2); if (l < 1e-6f) continue; C = l - 1; V n = W2 * (1 / l); g1 = n * m[1]; g2 = n * m[3]; }
                    else { C = dot(U, W2); g1 = W2 * m[0] + U * m[1]; g2 = W2 * m[2] + U * m[3]; }
                    V g0 = (g1 + g2) * -1.f; float W = wa * dot(g0, g0) + wb * dot(g1, g1) + wc * dot(g2, g2); if (W < 1e-12f) continue;
                    float lam = -C / (W + idt2 / (ks[e] * A));
                    x[t[0]] = x[t[0]] + g0 * (lam * wa); x[t[1]] = x[t[1]] + g1 * (lam * wb); x[t[2]] = x[t[2]] + g2 * (lam * wc);
                }
            }
        }
        for (size_t c = 0; c + 1 < hs.size(); c++) {
            int A = hs[c], B = hs[c + 1];
            #pragma omp parallel for if (B - A > 1000)
            for (int q = A; q < B; q++) {
                int i = ho[q]; const int* h = s->hinge + i * 4; const float* k = s->hc + i * 4;
                V C = x[h[0]] * k[0] + x[h[1]] * k[1] + x[h[2]] * k[2] + x[h[3]] * k[3];
                if (s->hr && s->hr[i] != 0) { V e = x[h[1]] - x[h[0]]; C = C - unit(unit(cross(e, x[h[2]] - x[h[0]])) - unit(cross(e, x[h[3]] - x[h[0]]))) * s->hr[i]; }
                float W = w[h[0]] * k[0] * k[0] + w[h[1]] * k[1] * k[1] + w[h[2]] * k[2] * k[2] + w[h[3]] * k[3] * k[3]; if (W < 1e-12f) continue;
                V lam = C * (-1 / (W + idt2 / s->hk[i])); for (int j = 0; j < 4; j++) x[h[j]] = x[h[j]] + lam * (w[h[j]] * k[j]);
            }
        }
        if (s->self_r > 0) {
            #pragma omp parallel for schedule(static, 512)
            for (int i = 0; i < nv; i++) {
                V sum{0, 0, 0}, fr{0, 0, 0}; int m = 0;
                if (w[i] > 0) for (int j = 0; j < nbn[i]; j++) {
                    int o = nbs[(size_t)i * K + j]; V d = x[i] - x[o]; float l2 = dot(d, d), r = s->self_r; if (l2 >= r * r || l2 < 1e-14f) continue;
                    for (size_t z = 0; z < ring[i].size(); z++) if (ring[i][z] == o) r = std::min(r, ringd[i][z]);
                    float l = sqrtf(l2); if (l >= r) continue; float share = w[i] / (w[i] + w[o]);
                    sum = sum + d * ((r - l) / l * share); m++;
                    fr = fr + ((x[o] - p[o]) - (x[i] - p[i])) * .5f;
                }
                corr[i] = m ? sum * (1.f / std::max(1.f, m * .5f)) + fr * (.35f / m) : V{0, 0, 0};
            }
            #pragma omp parallel for
            for (int i = 0; i < nv; i++) x[i] = x[i] + corr[i];
        }
        #pragma omp parallel for
        for (int i = 0; i < nv; i++) {
            if (w[i] <= 0) continue;
            float d; V gr;
            if (s->sdf && sample(g, x[i], d, gr) && d < s->thick[i]) {
                V n = unit(gr); float pen = std::min(s->thick[i] - d, .01f); x[i] = x[i] + n * pen; V dx = x[i] - p[i]; V tn = dx - n * dot(dx, n); float l = len(tn), f = s->mu * pen;
                x[i] = x[i] - tn * (l < f ? 1.f : f / std::max(l, 1e-9f));
            }
            if (x[i].z < s->floor_z) { x[i].z = s->floor_z; x[i].x = p[i].x; x[i].y = p[i].y; }
            vel[i] = (x[i] - p[i]) * (keep / dt);
        }
    }
    double e = 0; for (int i = 0; i < nv; i++) e += dot(vel[i], vel[i]); return (float)sqrt(e / nv);
}

// ---------------------------------------------------------------- bounding volumes for rays and nearest points
struct Node { V lo, hi; int a, b; };   // b > 0: leaf of b triangles from a; else children a, a + 1
struct Bvh { std::vector<Node> n; std::vector<int> id; const V* v; const int* t; };
static void grow(Bvh& B, int at, int s, int e, const std::vector<V>& c, const std::vector<V>& lo, const std::vector<V>& hi) {
    V l{1e9f, 1e9f, 1e9f}, h{-1e9f, -1e9f, -1e9f}, cl = l, ch = h;
    for (int i = s; i < e; i++) { int q = B.id[i]; l = {std::min(l.x, lo[q].x), std::min(l.y, lo[q].y), std::min(l.z, lo[q].z)}; h = {std::max(h.x, hi[q].x), std::max(h.y, hi[q].y), std::max(h.z, hi[q].z)}; cl = {std::min(cl.x, c[q].x), std::min(cl.y, c[q].y), std::min(cl.z, c[q].z)}; ch = {std::max(ch.x, c[q].x), std::max(ch.y, c[q].y), std::max(ch.z, c[q].z)}; }
    B.n[at].lo = l; B.n[at].hi = h; if (e - s <= 4) { B.n[at].a = s; B.n[at].b = e - s; return; }
    V d = ch - cl; int ax = d.x > d.y ? (d.x > d.z ? 0 : 2) : (d.y > d.z ? 1 : 2); int m = (s + e) / 2;
    auto key = [&](int q) { return ax == 0 ? c[q].x : ax == 1 ? c[q].y : c[q].z; };
    std::nth_element(B.id.begin() + s, B.id.begin() + m, B.id.begin() + e, [&](int a, int b) { return key(a) < key(b); });
    int k = (int)B.n.size(); B.n.push_back({}); B.n.push_back({}); B.n[at].a = k; B.n[at].b = 0; grow(B, k, s, m, c, lo, hi); grow(B, k + 1, m, e, c, lo, hi);
}
static void make(Bvh& B, const V* v, int nt, const int* t) {
    B.v = v; B.t = t; B.id.resize(nt); std::vector<V> c(nt), lo(nt), hi(nt);
    for (int i = 0; i < nt; i++) { B.id[i] = i; V a = v[t[i * 3]], b = v[t[i * 3 + 1]], d = v[t[i * 3 + 2]]; c[i] = (a + b + d) * (1 / 3.f); lo[i] = {mn(a.x, b.x, d.x), mn(a.y, b.y, d.y), mn(a.z, b.z, d.z)}; hi[i] = {mx(a.x, b.x, d.x), mx(a.y, b.y, d.y), mx(a.z, b.z, d.z)}; }
    B.n.reserve(nt * 2 + 2); B.n.push_back({}); if (nt) grow(B, 0, 0, nt, c, lo, hi);
}
static float ray(const Bvh& B, V o, V d, float tmax) {
    V inv{1 / (fabsf(d.x) < 1e-9f ? 1e-9f : d.x), 1 / (fabsf(d.y) < 1e-9f ? 1e-9f : d.y), 1 / (fabsf(d.z) < 1e-9f ? 1e-9f : d.z)}; int st[64], sp = 0; st[sp++] = 0; float best = tmax;
    while (sp) { const Node& n = B.n[st[--sp]];
        float x1 = (n.lo.x - o.x) * inv.x, x2 = (n.hi.x - o.x) * inv.x, y1 = (n.lo.y - o.y) * inv.y, y2 = (n.hi.y - o.y) * inv.y, z1 = (n.lo.z - o.z) * inv.z, z2 = (n.hi.z - o.z) * inv.z;
        float a = std::max(mx(std::min(x1, x2), std::min(y1, y2), std::min(z1, z2)), 0.f), b = std::min(mn(std::max(x1, x2), std::max(y1, y2), std::max(z1, z2)), best); if (a > b) continue;
        if (n.b == 0) { st[sp++] = n.a; st[sp++] = n.a + 1; continue; }
        for (int i = n.a; i < n.a + n.b; i++) { const int* t = B.t + B.id[i] * 3; V e1 = B.v[t[1]] - B.v[t[0]], e2 = B.v[t[2]] - B.v[t[0]]; V p = cross(d, e2); float det = dot(e1, p); if (fabsf(det) < 1e-14f) continue; float k = 1 / det; V s = o - B.v[t[0]]; float u = dot(s, p) * k; if (u < 0 || u > 1) continue; V q = cross(s, e1); float v = dot(d, q) * k; if (v < 0 || u + v > 1) continue; float tt = dot(e2, q) * k; if (tt > 1e-5f && tt < best) best = tt; } }
    return best;
}
// share of the hemisphere that is open (cosine weighted, what is hit further off darkens less)
API void occlusion(int nv, const V* v, int nt, const int* t, int np, const V* p, const V* n, int rays, float far_, float lift, float* out) {
    Bvh B; make(B, v, nt, t);
    #pragma omp parallel for schedule(dynamic, 256)
    for (int i = 0; i < np; i++) {
        V z = n[i], a = fabsf(z.x) > .8f ? V{0, 1, 0} : V{1, 0, 0}, x = unit(cross(a, z)), y = cross(z, x); float sum = 0; V o = p[i] + z * lift; uint32_t seed = (uint32_t)i * 2654435761u; float turn = (seed >> 8 & 0xffff) / 65536.f;
        for (int k = 0; k < rays; k++) { float u = (k + .5f) / rays, ph = 6.2831853f * fmodf(k * .61803399f + turn, 1.f), r = sqrtf(u), c = sqrtf(1 - u); V d = x * (r * cosf(ph)) + y * (r * sinf(ph)) + z * c; float h = ray(B, o, d, far_); sum += h >= far_ ? 1.f : (h / far_) * (h / far_) * .7f; }
        out[i] = sum / rays;
    }
}
API void cast(int nv, const V* v, int nt, const int* t, int np, const V* p, const V* d, float far_, float* out) {
    Bvh B; make(B, v, nt, t);
    #pragma omp parallel for schedule(dynamic, 256)
    for (int i = 0; i < np; i++) out[i] = ray(B, p[i], d[i], far_);
}
API void nearest_points(int nv, const V* v, int nt, const int* t, int np, const V* p, const V* normal, int* tri, float* bary, float* dist) {
    Bvh B; make(B, v, nt, t);
    #pragma omp parallel for schedule(dynamic, 256)
    for (int i = 0; i < np; i++) {
        float best = 1e18f; int st[64], sp = 0; st[sp++] = 0; int bt = 0; float bb[3] = {1, 0, 0};
        while (sp) { const Node& n = B.n[st[--sp]]; float dx = mx(n.lo.x - p[i].x, 0.f, p[i].x - n.hi.x), dy = mx(n.lo.y - p[i].y, 0.f, p[i].y - n.hi.y), dz = mx(n.lo.z - p[i].z, 0.f, p[i].z - n.hi.z); if (dx * dx + dy * dy + dz * dz >= best) continue;
            if (n.b == 0) { st[sp++] = n.a; st[sp++] = n.a + 1; continue; }
            for (int k = n.a; k < n.a + n.b; k++) { const int* q = t + B.id[k] * 3; if (normal) { V nn = cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]]); if (dot(nn, normal[i]) < 0) continue; } float ba[3]; int w; V c = nearest(p[i], v[q[0]], v[q[1]], v[q[2]], ba, &w); V d = p[i] - c; float dd = dot(d, d); if (dd < best) { best = dd; bt = B.id[k]; bb[0] = ba[0]; bb[1] = ba[1]; bb[2] = ba[2]; } } }
        tri[i] = bt; bary[i * 3] = bb[0]; bary[i * 3 + 1] = bb[1]; bary[i * 3 + 2] = bb[2]; dist[i] = best < 1e17f ? sqrtf(best) : 1e9f;
    }
}

// ---------------------------------------------------------------- rasterise k channels of corner values into an atlas (v up)
API void raster(int size, int nt, const float* uv, int k, const float* val, float* img, int* owner) {
    #pragma omp parallel
    {
        int T = omp_get_num_threads(), me = omp_get_thread_num(); int y0 = (int)((int64_t)size * me / T), y1 = (int)((int64_t)size * (me + 1) / T);
        for (int i = 0; i < nt; i++) {
            const float* u = uv + (int64_t)i * 6; float ax = u[0] * size, ay = u[1] * size, bx = u[2] * size, by = u[3] * size, cx = u[4] * size, cy = u[5] * size;
            float det = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay); if (fabsf(det) < 1e-9f) continue; float inv = 1 / det;
            int ly = std::max(y0, (int)floorf(mn(ay, by, cy) - .5f)), hy = std::min(y1 - 1, (int)ceilf(mx(ay, by, cy) - .5f)); if (ly > hy) continue;
            int lx = std::max(0, (int)floorf(mn(ax, bx, cx) - .5f)), hx = std::min(size - 1, (int)ceilf(mx(ax, bx, cx) - .5f));
            for (int y = ly; y <= hy; y++) for (int x = lx; x <= hx; x++) {
                float px = x + .5f, py = y + .5f; float b = ((px - ax) * (cy - ay) - (cx - ax) * (py - ay)) * inv, c = ((bx - ax) * (py - ay) - (px - ax) * (by - ay)) * inv, a = 1 - b - c; const float E = -.0005f; if (a < E || b < E || c < E) continue;
                float* o = img + ((int64_t)y * size + x) * k; const float* q = val + (int64_t)i * 3 * k; for (int j = 0; j < k; j++) o[j] = q[j] * a + q[k + j] * b + q[2 * k + j] * c; owner[(int64_t)y * size + x] = i + 1;
            }
        }
    }
}
// fills texels nobody owns from their neighbours, `times` rings outwards
API void dilate(int size, int k, float* img, int* owner, int times) {
    std::vector<int64_t> todo, ring;
    for (int64_t i = 0; i < (int64_t)size * size; i++) if (!owner[i]) todo.push_back(i);
    for (int r = 0; r < times && !todo.empty(); r++) {
        ring.clear(); std::vector<int64_t> rest; std::vector<float> vals; std::vector<float> s(k);
        for (int64_t i : todo) { int x = (int)(i % size), y = (int)(i / size), n = 0; std::fill(s.begin(), s.end(), 0.f); for (int d = 0; d < 9; d++) { int a = x + d % 3 - 1, b = y + d / 3 - 1; if (a < 0 || b < 0 || a >= size || b >= size) continue; int64_t q = (int64_t)b * size + a; if (!owner[q]) continue; n++; for (int j = 0; j < k; j++) s[j] += img[q * k + j]; } if (n) { ring.push_back(i); for (int j = 0; j < k; j++) vals.push_back(s[j] / n); } else rest.push_back(i); }
        for (size_t q = 0; q < ring.size(); q++) { for (int j = 0; j < k; j++) img[ring[q] * k + j] = vals[q * k + j]; owner[ring[q]] = -1; } todo.swap(rest);
    }
}

// ---------------------------------------------------------------- half-edge collapse. chart[t]: a vertex between charts, or on a rim, only slides along that line.
// keep[v] > 1 makes a vertex dearer; >= 1e6 never goes. Returns the number of triangles left at the front of tri.
struct Q { double a[10]; void add(const Q& o) { for (int i = 0; i < 10; i++) a[i] += o.a[i]; } };
static Q plane(V n, float d, double w) { Q q; double x = n.x, y = n.y, z = n.z, e = d; double v[10] = {x * x, x * y, x * z, x * e, y * y, y * z, y * e, z * z, z * e, e * e}; for (int i = 0; i < 10; i++) q.a[i] = v[i] * w; return q; }
static double err(const Q& q, V p) { double x = p.x, y = p.y, z = p.z; return q.a[0] * x * x + 2 * q.a[1] * x * y + 2 * q.a[2] * x * z + 2 * q.a[3] * x + q.a[4] * y * y + 2 * q.a[5] * y * z + 2 * q.a[6] * y + q.a[7] * z * z + 2 * q.a[8] * z + q.a[9]; }
API int collapse(int nv, const V* v, int nt, int* tri, const int* chart, const float* keep, int goal, float max_edge, float rim_weight, int* tag) {
    std::vector<std::vector<int>> vt(nv); for (int i = 0; i < nt; i++) for (int k = 0; k < 3; k++) vt[tri[i * 3 + k]].push_back(i);
    std::vector<Q> q(nv); for (auto& e : q) memset(&e, 0, sizeof(Q)); std::vector<uint8_t> dead(nt, 0), gone(nv, 0); std::vector<int> ver(nv, 0);
    for (int i = 0; i < nt; i++) { V a = v[tri[i * 3]], b = v[tri[i * 3 + 1]], c = v[tri[i * 3 + 2]]; V n = cross(b - a, c - a); float A = len(n) * .5f; n = unit(n); Q p = plane(n, -dot(n, a), A); for (int k = 0; k < 3; k++) q[tri[i * 3 + k]].add(p); }
    auto line = [&](int a, int b) { int n = 0, c0 = -1; bool diff = false; for (int t : vt[a]) { if (dead[t]) continue; const int* T = tri + t * 3; if (T[0] == b || T[1] == b || T[2] == b) { n++; if (c0 < 0) c0 = chart[t]; else if (chart[t] != c0) diff = true; } } return n == 1 || n > 2 || diff; };
    std::vector<uint8_t> onl(nv, 0);
    for (int i = 0; i < nt; i++) for (int k = 0; k < 3; k++) { int a = tri[i * 3 + k], b = tri[i * 3 + (k + 1) % 3]; if (line(a, b)) { onl[a] = onl[b] = 1; V e = unit(v[b] - v[a]); V fn = unit(cross(v[tri[i * 3 + 1]] - v[tri[i * 3]], v[tri[i * 3 + 2]] - v[tri[i * 3]])); V n = unit(cross(e, fn)); float l = len(v[b] - v[a]); Q p = plane(n, -dot(n, v[a]), l * l * rim_weight); q[a].add(p); q[b].add(p); } }
    auto lines_at = [&](int a) { std::vector<int> o; for (int t : vt[a]) { if (dead[t]) continue; for (int k = 0; k < 3; k++) { int b = tri[t * 3 + k]; if (b != a && line(a, b) && std::find(o.begin(), o.end(), b) == o.end()) o.push_back(b); } } return (int)o.size(); };
    std::vector<uint8_t> corner(nv, 0); for (int i = 0; i < nv; i++) if (onl[i] && lines_at(i) != 2) corner[i] = 1;
    struct E { double c; int a, b, va, vb; bool operator<(const E& o) const { return c > o.c; } }; std::priority_queue<E> pq;
    auto push = [&](int a, int b) { if (corner[a] || keep[a] >= 1e6f) return; if (onl[a] && !(onl[b] && line(a, b))) return; float l = len(v[a] - v[b]); if (l > max_edge) return; Q s = q[a]; s.add(q[b]); double c = std::max(0., err(s, v[b])) * keep[a] + 1e-9 * l * l * keep[a]; pq.push({c, a, b, ver[a], ver[b]}); };
    for (int i = 0; i < nt; i++) for (int k = 0; k < 3; k++) { push(tri[i * 3 + k], tri[i * 3 + (k + 1) % 3]); push(tri[i * 3 + (k + 1) % 3], tri[i * 3 + k]); }
    int left = nt;
    while (left > goal && !pq.empty()) {
        E e = pq.top(); pq.pop(); if (gone[e.a] || gone[e.b] || ver[e.a] != e.va || ver[e.b] != e.vb) continue; int a = e.a, b = e.b; if (onl[a] && !line(a, b)) continue;
        std::vector<int> na, nb, both; int shared = 0;
        for (int t : vt[a]) if (!dead[t]) { bool has = false; for (int k = 0; k < 3; k++) { int o = tri[t * 3 + k]; if (o == b) has = true; if (o != a) na.push_back(o); } shared += has; }
        for (int t : vt[b]) if (!dead[t]) for (int k = 0; k < 3; k++) if (tri[t * 3 + k] != b) nb.push_back(tri[t * 3 + k]);
        std::sort(na.begin(), na.end()); na.erase(std::unique(na.begin(), na.end()), na.end()); std::sort(nb.begin(), nb.end()); nb.erase(std::unique(nb.begin(), nb.end()), nb.end()); std::set_intersection(na.begin(), na.end(), nb.begin(), nb.end(), std::back_inserter(both)); if ((int)both.size() != shared) continue;
        bool bad = false;
        for (int t : vt[a]) { if (dead[t]) continue; int* T = tri + t * 3; if (T[0] == b || T[1] == b || T[2] == b) continue; V o[3], m[3]; for (int k = 0; k < 3; k++) { o[k] = v[T[k]]; m[k] = T[k] == a ? v[b] : v[T[k]]; } V n0 = cross(o[1] - o[0], o[2] - o[0]), n1 = cross(m[1] - m[0], m[2] - m[0]); float l1 = len(n1); if (dot(unit(n0), unit(n1)) < .3f) { bad = true; break; } float L = mx(len(m[1] - m[0]), len(m[2] - m[1]), len(m[0] - m[2])); if (l1 < L * L * .06f || L > max_edge * 1.5f) { bad = true; break; } }
        if (bad) continue;
        for (int t : vt[a]) { if (dead[t]) continue; int* T = tri + t * 3; if (T[0] == b || T[1] == b || T[2] == b) { dead[t] = 1; left--; continue; } for (int k = 0; k < 3; k++) if (T[k] == a) T[k] = b; vt[b].push_back(t); }
        gone[a] = 1; q[b].add(q[a]); ver[b]++; std::vector<int> l; for (int t : vt[b]) if (!dead[t]) l.push_back(t); vt[b] = l;
        for (int o : na) if (!gone[o] && o != b) { std::vector<int> l2; for (int t : vt[o]) if (!dead[t]) l2.push_back(t); vt[o] = l2; }
        std::vector<int> around; for (int t : vt[b]) for (int k = 0; k < 3; k++) if (tri[t * 3 + k] != b) around.push_back(tri[t * 3 + k]); std::sort(around.begin(), around.end()); around.erase(std::unique(around.begin(), around.end()), around.end());
        for (int o : around) { push(o, b); push(b, o); }
    }
    int k = 0; for (int i = 0; i < nt; i++) if (!dead[i]) { for (int j = 0; j < 3; j++) tri[k * 3 + j] = tri[i * 3 + j]; if (tag) tag[k] = i; k++; } return k;
}
