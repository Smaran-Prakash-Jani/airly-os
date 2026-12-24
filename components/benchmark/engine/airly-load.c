// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS
/* Airly Benchmark: the load. Usage: airly-load cpu THREADS SECONDS | gpu SECONDS
 * Prints one line a second: "S <work done that second>", and "I <text>" for information.
 * OpenGL ES through EGL without a window, so it runs on any desktop. Libraries are loaded at run time. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }

/* ---- CPU: whole-number and decimal work, plus memory reads that leave the small caches ---- */
static atomic_int stop_all;
typedef struct { _Alignas(64) atomic_ulong rounds; double sink; } Worker;
#define WORDS (1 << 16) /* 512 KB per thread */
static void *work(void *p)
{
    Worker *w = p;
    uint64_t *m = malloc(WORDS * 8), x = 0x9E3779B97F4A7C15ull ^ (uintptr_t)p;
    if (!m) return NULL;
    for (int i = 0; i < WORDS; i++) m[i] = i * 2654435761u;
    double f[8] = {1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8};
    while (!atomic_load_explicit(&stop_all, memory_order_relaxed)) {
        for (int i = 0; i < 10000; i++) {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17;
            m[x & (WORDS - 1)] += x;
            for (int k = 0; k < 8; k++) f[k] = f[k] * 0.999999 + 1.0 / (f[k] + 1.0);
        }
        atomic_fetch_add_explicit(&w->rounds, 1, memory_order_relaxed);
    }
    for (int k = 0; k < 8; k++) w->sink += f[k] + m[k];
    free(m);
    return NULL;
}
static int cpu(int n, double secs)
{
    Worker *w = aligned_alloc(64, n * sizeof *w);
    pthread_t *t = calloc(n, sizeof *t);
    if (!w || !t) return 1;
    memset(w, 0, n * sizeof *w);
    for (int i = 0; i < n; i++) if (pthread_create(&t[i], NULL, work, &w[i])) return 1;
    double start = now(), last = start; unsigned long before = 0;
    while (now() - start < secs) {
        usleep(1000000);
        unsigned long sum = 0; for (int i = 0; i < n; i++) sum += atomic_load(&w[i].rounds);
        double t1 = now();
        printf("S %.2f\n", (sum - before) / (t1 - last) / 100.0); /* million steps a second */
        fflush(stdout); before = sum; last = t1;
    }
    atomic_store(&stop_all, 1);
    for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
    return 0;
}

/* ---- GPU ---- */
typedef void *P; typedef unsigned U; typedef int I;
static void *egl, *gles;
#define E(ret, name, args) ret (*name) args = (ret (*) args)dlsym(egl, #name)
#define G(ret, name, args) ret (*name) args = (ret (*) args)dlsym(gles, #name); if (!name) { puts("I missing " #name); return 1; }
static const char *VS = "#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0.,1.);}";
static const char *FS =
    "#version 300 es\nprecision highp float;uniform float t;out vec4 c;\n"
    "void main(){vec2 p=(gl_FragCoord.xy-vec2(960.,540.))/540.;vec3 a=vec3(p,t);vec3 s=vec3(0.);\n"
    "for(int i=0;i<220;i++){a=abs(a.yzx*1.03-vec3(.4,.2,.3));a+=.02*sin(a.zxy*3.+t);s+=exp(-8.*abs(dot(a,a)-.6))*vec3(.02,.03,.05);}\n"
    "c=vec4(s,1.);}";
static int gpu(double secs)
{
    egl = dlopen("libEGL.so.1", RTLD_NOW); gles = dlopen("libGLESv2.so.2", RTLD_NOW);
    if (!egl || !gles) { puts("I no EGL or OpenGL ES on this system"); return 1; }
    E(P, eglGetProcAddress, (const char *)); E(U, eglInitialize, (P, I *, I *)); E(U, eglBindAPI, (U));
    E(U, eglChooseConfig, (P, const I *, P *, I, I *)); E(P, eglCreateContext, (P, P, P, const I *));
    E(U, eglMakeCurrent, (P, P, P, P));
    U (*queryDevices)(I, P *, I *) = (U (*)(I, P *, I *))eglGetProcAddress("eglQueryDevicesEXT");
    P (*platformDisplay)(U, P, const I *) = (P (*)(U, P, const I *))eglGetProcAddress("eglGetPlatformDisplayEXT");
    G(const unsigned char *, glGetString, (U));
    P dev[16]; I n = 0;
    if (!queryDevices || !platformDisplay || !queryDevices(16, dev, &n) || n < 1) { puts("I no GPU found"); return 1; }
    /* First NVIDIA, then any other real GPU; never the CPU pretending to be one. */
    P dpy = NULL;
    for (int pass = 0; pass < 2 && !dpy; pass++)
        for (int i = 0; i < n && !dpy; i++) {
            P d = platformDisplay(0x313F, dev[i], NULL); I ma, mi, nc = 0; P cfg = NULL;
            if (!d || !eglInitialize(d, &ma, &mi)) continue;
            I ca[] = {0x3040, 0x40, 0x3033, 0x1, 0x3038}, xa[] = {0x3098, 3, 0x3038};
            eglBindAPI(0x30A0); eglChooseConfig(d, ca, &cfg, 1, &nc);
            P ctx = eglCreateContext(d, nc ? cfg : NULL, NULL, xa);
            if (ctx && eglMakeCurrent(d, NULL, NULL, ctx)) {
                const char *r = (const char *)glGetString(0x1F01);
                int soft = !r || strstr(r, "llvmpipe") || strstr(r, "softpipe") || strstr(r, "swrast");
                if (!soft && (pass || strstr(r, "NVIDIA"))) { dpy = d; printf("I %s\n", r); break; }
                eglMakeCurrent(d, NULL, NULL, NULL);
            }
            /* left initialised on purpose: the same display is asked again in the second pass */
        }
    if (!dpy) { puts("I no real GPU driver found"); return 1; }
    G(void, glGenFramebuffers, (I, U *)); G(void, glBindFramebuffer, (U, U)); G(void, glGenTextures, (I, U *));
    G(void, glBindTexture, (U, U)); G(void, glTexStorage2D, (U, I, U, I, I));
    G(void, glFramebufferTexture2D, (U, U, U, U, I)); G(U, glCheckFramebufferStatus, (U));
    G(U, glCreateShader, (U)); G(void, glShaderSource, (U, I, const char *const *, const I *)); G(void, glCompileShader, (U));
    G(U, glCreateProgram, (void)); G(void, glAttachShader, (U, U)); G(void, glLinkProgram, (U)); G(void, glUseProgram, (U));
    G(void, glGetProgramiv, (U, U, I *)); G(I, glGetUniformLocation, (U, const char *)); G(void, glUniform1f, (I, float));
    G(void, glViewport, (I, I, I, I)); G(void, glDrawArrays, (U, I, I)); G(void, glFinish, (void));
    G(void, glGenVertexArrays, (I, U *)); G(void, glBindVertexArray, (U)); G(U, glGetError, (void));
    U tex, fbo, vao, vs = glCreateShader(0x8B31), fs = glCreateShader(0x8B30), pr = glCreateProgram(); I ok = 0;
    glGenTextures(1, &tex); glBindTexture(0x0DE1, tex); glTexStorage2D(0x0DE1, 1, 0x8058, 1920, 1080);
    glGenFramebuffers(1, &fbo); glBindFramebuffer(0x8D40, fbo); glFramebufferTexture2D(0x8D40, 0x8CE0, 0x0DE1, tex, 0);
    glShaderSource(vs, 1, &VS, NULL); glCompileShader(vs); glShaderSource(fs, 1, &FS, NULL); glCompileShader(fs);
    glAttachShader(pr, vs); glAttachShader(pr, fs); glLinkProgram(pr); glGetProgramiv(pr, 0x8B82, &ok);
    if (!ok || glCheckFramebufferStatus(0x8D40) != 0x8CD5) { puts("I the GPU could not prepare the test picture"); return 1; }
    glGenVertexArrays(1, &vao); glBindVertexArray(vao); glUseProgram(pr); glViewport(0, 0, 1920, 1080);
    I ut = glGetUniformLocation(pr, "t");
    double start = now(), last = start; int frames = 0;
    while (now() - start < secs) {
        glUniform1f(ut, (float)(now() - start) * .3f); glDrawArrays(4, 0, 3); glFinish(); frames++;
        double t = now();
        if (t - last >= 1.0) {
            if (glGetError()) { puts("I the GPU reported an error"); return 1; }
            printf("S %.2f\n", frames / (t - last)); fflush(stdout); frames = 0; last = t;
        }
    }
    return 0;
}
int main(int c, char **v)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (c == 4 && !strcmp(v[1], "cpu") && atoi(v[2]) > 0 && atoi(v[2]) <= 1024) return cpu(atoi(v[2]), atof(v[3]));
    if (c == 3 && !strcmp(v[1], "gpu")) return gpu(atof(v[2]));
    fputs("usage: airly-load cpu THREADS SECONDS | gpu SECONDS\n", stderr); return 2;
}
