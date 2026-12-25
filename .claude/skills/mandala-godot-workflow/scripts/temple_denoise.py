# Убирает зерно из запечённого света храма (OpenImageDenoise через композитор Blender) — запускать между bake … light и temple_mix.py.
# blender -b --factory-startup --python temple_denoise.py -- <папка запекания> [части]   Исходные слои остаются как *_raw.npy
import bpy, sys, os, glob, time
import numpy as np
A = sys.argv[sys.argv.index('--') + 1:]; SRC = A[0]; PART = A[1].split(',') if len(A) > 1 else ['arch', 'dome', 'wall', 'floor', 'flora']; T0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True); SC = bpy.context.scene; TMP = os.path.join(SRC, '_dn.exr')
def fill(a, m):                                      # пустоту между кусками развёртки закрываем цветом соседей, иначе края темнеют
    if a.shape[0] <= 2 or m.all(): return a
    A_ = a * m[..., None]; f = lambda x: x[0::2, 0::2] + x[1::2, 0::2] + x[0::2, 1::2] + x[1::2, 1::2]; w = f(m.astype('f4')); c = f(A_) / np.maximum(w, 1e-6)[..., None]; c = fill(c, w > 0); return np.where(m[..., None], a, np.repeat(np.repeat(c, 2, 0), 2, 1))
def denoise(a):
    n = a.shape[0]; I = bpy.data.images.new('i', n, n, float_buffer=True, is_data=True); p = np.ones((n, n, 4), 'f4'); p[..., :3] = a; I.pixels.foreach_set(p.ravel()); I.update()
    g = bpy.data.node_groups.new('c', 'CompositorNodeTree'); g.interface.new_socket('Image', in_out='OUTPUT', socket_type='NodeSocketColor'); im = g.nodes.new('CompositorNodeImage'); im.image = I; d = g.nodes.new('CompositorNodeDenoise'); o = g.nodes.new('NodeGroupOutput'); g.links.new(im.outputs[0], d.inputs[0]); g.links.new(d.outputs[0], o.inputs[0])
    if 'HDR' in d.inputs: d.inputs['HDR'].default_value = True
    SC.compositing_node_group = g; SC.render.use_compositing = True; SC.render.resolution_x = SC.render.resolution_y = n; SC.render.resolution_percentage = 100; SC.view_settings.view_transform = 'Raw'; SC.render.image_settings.file_format = 'OPEN_EXR'; SC.render.image_settings.color_depth = '32'; SC.render.filepath = TMP
    if SC.camera is None: c = bpy.data.objects.new('c', bpy.data.cameras.new('c')); SC.collection.objects.link(c); SC.camera = c
    bpy.ops.render.render(write_still=True); R = bpy.data.images.load(TMP); R.colorspace_settings.name = 'Non-Color'; q = np.empty(n * n * 4, 'f4'); R.pixels.foreach_get(q); [bpy.data.images.remove(x) for x in (I, R)]; bpy.data.node_groups.remove(g); return q.reshape(n, n, 4)[..., :3]
def calm(a, m):                                      # узкие кромки: OIDN принимает зерно за рисунок — среднее по похожим соседям, границы теней остаются
    m = m.astype('f4')
    def near(st, ref, sr):
        L = ref; A_ = np.zeros_like(a); W = np.zeros_like(m)
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                r = lambda x: np.roll(x, (dy * st, dx * st), (0, 1)); w = r(m) * np.float32(np.exp(-(dx * dx + dy * dy) / 4))
                if L is not None: w = w * np.exp(-((r(L) - L) / (sr * L + .01)) ** 2)
                A_ += r(a) * w[..., None]; W += w
        return A_ / np.maximum(W, 1e-6)[..., None]
    for st, sr in ((1, .5), (2, .3)): ref = near(1, None, 0).mean(2); a = near(st, ref, sr)
    return a
for k in PART:
    for b in range(3):
        p = os.path.join(SRC, f'{k}_light{b}.npy'); r = p.replace('.npy', '_raw.npy')
        if not os.path.exists(r): os.rename(p, r)
        a = np.minimum(np.load(r).astype('f4'), 6); m = a.sum(2) > 0; q = calm(denoise(fill(a, m)), m); ok = abs(q[m].mean() / a[m].mean() - 1); g0, g1 = (np.abs(np.diff(x.mean(2), axis=1))[m[:, 1:] & m[:, :-1]].mean() for x in (a, q)); np.save(p, (np.maximum(q, 1e-5) * m[..., None]).astype('f2'))
        print('[D] %5.1fс %s_light%d яркость изменилась на %.1f%%, зерно %.4f → %.4f' % (time.time() - T0, k, b, ok * 100, g0, g1), flush=True)
if os.path.exists(TMP): os.remove(TMP)
