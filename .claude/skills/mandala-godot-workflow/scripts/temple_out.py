# Вторая часть temple_build.py: просмотр (preview) или запекание (bake)
if MODE == 'preview':
    SC.cycles.samples = int(A[2]) if len(A) > 2 else 24; SC.cycles.use_denoising = True; SC.render.resolution_x, SC.render.resolution_y = map(int, os.environ.get('RES', '768x432').split('x'))
    cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); SC.collection.objects.link(co); SC.camera = co; cam.angle = math.radians(92)
    views = {'a_front': ((0, -5, 2.9), (0, 12, 4.6)), 'b_dome': ((0, -4, 2.0), (0, 1.0, 12)), 'c_diag': ((-6, -6, 2.6), (12, 13, 5.0)), 'd_door': ((0, 9, 2.6), (0, 20, 4.2)), 'e_wall': ((4, 9.5, 2.6), (11, 18, 4.6)), 'f_pillar': ((1.5, 8.5, 3.2), (5, 12, 5.6)), 'g_near': ((3.4, 10.0, 2.4), (6.4, 13.5, 2.2)), 'h_flora': ((1.6, 9.6, 6.9), (3.2, 11.8, 7.7)), 'i_lamp': ((2.4, 13.6, 2.5), (3.45, 15.7, 1.7)), 'j_hang': ((7.6, 13.2, 5.9), (8.5, 14.6, 5.4))}
    from mathutils import Vector
    for n in (A[3].split(',') if len(A) > 3 else views):
        k = next(v for v in views if v.startswith(n)); p, q = views[k]; co.location = p; co.rotation_euler = (Vector(q) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); SC.render.filepath = os.path.join(OUT, k + '.png'); bpy.ops.render.render(write_still=True); log('кадр', k)
def pack(me, size, gap=8):
    """Острова развёртки: одинаковая плотность (точек на метр), поворот по наименьшему прямоугольнику, укладка полками"""
    n = len(me.loops); uv = np.empty(n * 2, 'f4'); me.uv_layers['bake'].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2).astype(float)
    if 'man' in me.uv_layers: m = np.empty(n * 2, 'f4'); me.uv_layers['man'].data.foreach_get('uv', m); m = m.reshape(-1, 2); w = m[:, 0] > 50; uv[w] = m[w]; me.uv_layers.remove(me.uv_layers['man'])
    vi = np.empty(n, int); me.loops.foreach_get('vertex_index', vi); nf = len(me.polygons); ls = np.empty(nf, int); lt = np.empty(nf, int); me.polygons.foreach_get('loop_start', ls); me.polygons.foreach_get('loop_total', lt); lf = np.repeat(np.arange(nf), lt); lf = lf[np.argsort(np.argsort(np.concatenate([np.arange(s, s + c) for s, c in zip(ls, lt)])))]
    par = list(range(nf))
    def find(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    seen = {}
    for l, key in enumerate(zip(vi.tolist(), np.round(uv[:, 0] * 2e4).astype(int).tolist(), np.round(uv[:, 1] * 2e4).astype(int).tolist())):
        f = int(lf[l]); g = seen.setdefault(key, f)
        if g != f: a, b = find(f), find(g); par[a] = b
    root = np.array([find(f) for f in range(nf)]); lr = root[lf]; ar = np.empty(nf); me.polygons.foreach_get('area', ar); order = np.argsort(lr, kind='stable'); cuts = np.flatnonzero(np.diff(lr[order])) + 1; isl = []
    nxt = np.arange(n) + 1; nxt[ls + lt - 1] = ls; cr = uv[:, 0] * uv[nxt, 1] - uv[nxt, 0] * uv[:, 1]; fa = np.abs(np.bincount(lf, cr, nf)) / 2; A3 = np.bincount(root, ar, nf); AU = np.bincount(root, fa, nf)
    for idx in np.split(order, cuts):
        r = lr[idx[0]]; q = uv[idx] * math.sqrt(A3[r] / max(AU[r], 1e-12)); best = None
        for a in np.arange(0, 90, 5) * pi / 180:
            c, s = cos(a), sin(a); x = q[:, 0] * c - q[:, 1] * s; y = q[:, 0] * s + q[:, 1] * c; w, h = np.ptp(x), np.ptp(y)
            if best is None or w * h < best[0] * .995: best = (w * h, x - x.min(), y - y.min(), w, h)
        _, x, y, w, h = best; isl.append((idx, x, y, w, h) if w >= h else (idx, h - y, x, h, w))
    isl.sort(key=lambda i: -i[4])
    def lay(k):                                      # k — точек на метр; полки по высоте
        x = y = gap; H = 0; out = []
        for _, _, _, w, h in isl:
            W_, H_ = w * k + gap, h * k + gap
            if x + W_ > size: x = gap; y += H; H = 0
            if W_ + gap > size or y + H_ > size: return None
            out.append((x, y)); x += W_; H = max(H, H_)
        return out
    lo, hi = 1., 2000.
    for _ in range(30): mid = (lo + hi) / 2; lo, hi = (mid, hi) if lay(mid) else (lo, mid)
    for (idx, x, y, w, h), (px, py) in zip(isl, lay(lo)): uv[idx, 0] = (x * lo + px) / size; uv[idx, 1] = (y * lo + py) / size
    me.uv_layers['bake'].data.foreach_set('uv', uv.ravel().astype('f4')); log('островов', len(isl), 'точек на метр %.0f' % lo)
if MODE == 'bake':
    # часть храма → своя текстура (свет + цвет вместе); материалы в glb: temple и temple_gold (блеск золота — в шейдере)
    SCALE = {'arch': 2, 'wall': 2, 'dome': 1, 'floor': 1, 'flora': .5}   # размер текстуры части от SIZE: колонны, стены и пол рассматривают вблизи
    SIZE, SPP = int(A[2]), int(A[3]); ONLY = A[4].split(',') if len(A) > 4 else list(PARTS)
    # грани поворачиваются лицом к зрителю, а невидимые ниоткуда из зала удаляются (точки обзора — где можно ходить, с запасом)
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    AV, AF = [], []
    for o in JO.values():
        v = np.empty(len(o.data.vertices) * 3, 'f4'); o.data.vertices.foreach_get('co', v); v = v.reshape(-1, 3); fs = [tuple(f.vertices) for f in o.data.polygons]
        for q in range(4): c, s = cos(q * pi / 2), sin(q * pi / 2); b = len(AV); AV += [(x * c - y * s, x * s + y * c, z) for x, y, z in v.tolist()]; AF += [tuple(i + b for i in f) for f in fs]
    TR = BVHTree.FromPolygons(AV, AF, epsilon=0.0); r2 = np.random.default_rng(3); VP = []
    for i in range(260): a = r2.random() * 2 * pi; R = 10.6 * math.sqrt(r2.random()); VP.append(Vector((R * cos(a), R * sin(a), .4 + 8.4 * r2.random() ** 1.3)))
    for R in (6.0, 10.4):
        for a in np.arange(12) * pi / 6: VP += [Vector((R * cos(a), R * sin(a), z)) for z in (.5, 2.5, 7.0)]
    import bmesh; r2.shuffle(VP); VN = np.array([tuple(p) for p in VP]); NV = len(VP)
    for k, o in JO.items():
        bm = bmesh.new(); bm.from_mesh(o.data); bm.faces.ensure_lookup_table(); keep = np.zeros(len(bm.faces), bool); flip = []
        TB = {}
        for tri in bm.calc_loop_triangles(): TB.setdefault(tri[0].face.index, []).append([np.array(l.vert.co) for l in tri])
        for f in bm.faces:                           # точки — случайные внутри треугольников грани: у больших граней их больше
            T3 = TB[f.index]; ar = np.array([np.linalg.norm(np.cross(b - a, c - a)) + 1e-9 for a, b, c in T3]); n = np.array(f.normal); np_ = int(np.clip(f.calc_area() * 25, 10, 60)); pos = neg = False
            if abs(np.linalg.norm(n) - 1) > .1: continue
            r_ = r2.random((np_, 2)); w = np.sqrt(r_[:, 0]); pk = r2.choice(len(T3), np_, p=ar / ar.sum()); P3 = [T3[k][0] * (1 - w[q]) + T3[k][1] * (w[q] * (1 - r_[q, 1])) + T3[k][2] * (w[q] * r_[q, 1]) for q, k in enumerate(pk)]; SD = (VN - P3[0]) @ n; st_ = f.index * 7 % NV; NT = max(NV, np_ * 8)
            for j_ in range(NT):
                v_ = (st_ + j_) % NV; s = SD[v_]
                if abs(s) < 1e-3 or (s > 0 and pos) or (s < 0 and neg): continue
                e = Vector(P3[j_ % np_] + n * (.004 if s > 0 else -.004)); d = VP[v_] - e; L = d.length
                if TR.ray_cast(e, d / L, L)[0] is None:
                    if s > 0: pos = True; break
                    neg = True
            keep[f.index] = pos or neg
            if neg and not pos: flip.append(f)
        kept = keep.copy()
        for f in bm.faces:                           # соседи видимых остаются — без дыр на стыках
            if not keep[f.index] and any(keep[g_.index] for e in f.edges for g_ in e.link_faces): kept[f.index] = True
        fs_ = set(flip); [fs_.add(f) for f in bm.faces if kept[f.index] and not keep[f.index] and any(g_ in fs_ for e in f.edges for g_ in e.link_faces)]
        tot = len(bm.faces); bmesh.ops.reverse_faces(bm, faces=list(fs_)); bmesh.ops.delete(bm, geom=[f for f in bm.faces if not kept[f.index]], context='FACES'); bm.to_mesh(o.data); bm.free(); o.data.update(); log(k, 'граней', tot, '→', len(o.data.polygons), 'перевёрнуто', len(fs_))
    bpy.context.view_layer.update(); SC.cycles.samples = SPP; SC.cycles.use_adaptive_sampling = False; SC.render.bake.use_clear = True; SC.render.bake.margin = 8; SC.render.bake.margin_type = 'EXTEND'
    for k, o in JO.items():
        o.data.uv_layers.new(name='bake'); o.data.uv_layers.active = o.data.uv_layers['bake']; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.0008, area_weight=0.0, correct_aspect=True, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
        pack(o.data, int(SIZE * SCALE[k]))
        u = np.empty(len(o.data.loops) * 2, 'f4'); o.data.uv_layers['bake'].data.foreach_get('uv', u); u = u.reshape(-1, 2); o.data.calc_loop_triangles(); T = np.empty(len(o.data.loop_triangles) * 3, int); o.data.loop_triangles.foreach_get('loops', T); q = u[T].reshape(-1, 3, 2); a = np.abs(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])).sum() / 2; ar = sum(f.area for f in o.data.polygons); log(k, 'развёртка занята на %.0f%%, площадь %.0f м², точек на метр %.0f' % (a * 100, ar, math.sqrt(a / ar) * SIZE))
    # 1) подробно (SIZE): цвет и нормаль рельефа; 2) мельче в LDIV раз: свет для трёх наклонов нормали (базис Half-Life 2) на простых
    #    материалах — быстро и без шума; 3) сборка temple_mix.py: цвет × свет в сторону нормали рельефа
    def target(o, sz, nm):
        I = bpy.data.images.new(nm, sz, sz, float_buffer=True); I.colorspace_settings.name = 'Non-Color'
        for m in o.data.materials: t = m.node_tree; n = t.nodes.get('BAKE') or t.nodes.new('ShaderNodeTexImage'); n.name = 'BAKE'; n.image = I; t.nodes.active = n; [setattr(x, 'select', x == n) for x in t.nodes]
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o; return I
    def store(I, nm): a = np.empty(I.size[0] * I.size[1] * 4, 'f4'); I.pixels.foreach_get(a); a = a.reshape(I.size[1], I.size[0], 4)[..., :3]; np.save(os.path.join(OUT, nm + '.npy'), a.astype('f2')); log('запечено', nm, 'среднее %.3f' % a.mean()); bpy.data.images.remove(I)
    B = SC.render.bake; WHAT = A[5].split(',') if len(A) > 5 else ['detail', 'light']; res = {k: int(SIZE * SCALE[k]) for k in JO}
    if 'detail' in WHAT:
        SC.cycles.samples = 5
        def solo(keep_):                             # считать только нужное: цвету не нужна нормаль, нормали — цвет (быстрее в разы)
            for m in MATS.values():
                t = m.node_tree; d = next((n for n in t.nodes if n.type == 'BSDF_DIFFUSE'), None)
                if d is None: continue
                for n in ('Color', 'Normal'):
                    if d.inputs[n].links: SAVED[m.name, n] = d.inputs[n].links[0].from_socket
                    if n != keep_: [t.links.remove(l) for l in list(d.inputs[n].links)]
                    elif (m.name, n) in SAVED and not d.inputs[n].links: t.links.new(SAVED[m.name, n], d.inputs[n])
        SAVED = {}
        for k in ONLY:
            solo('Color'); o = JO[k]; I = target(o, res[k], 'c'); B.use_pass_direct = B.use_pass_indirect = False; B.use_pass_color = True; bpy.ops.object.bake(type='DIFFUSE'); store(I, k + '_color')
            solo('Normal'); I = target(o, res[k], 'n'); B.normal_space = 'TANGENT'; bpy.ops.object.bake(type='NORMAL'); store(I, k + '_normal')
            if any(m.name == 'jali' for m in o.data.materials): I = target(o, res[k], 'e'); bpy.ops.object.bake(type='EMIT'); store(I, k + '_emit')
    LDIV = int(A[6]) if len(A) > 6 else 4            # во сколько раз текстура света мельче
    if 'light' in WHAT:
        SC.cycles.samples = SPP; NM = []
        AVG = {'medallion': .8, 'frieze': .75, 'lattice': .85, 'petals': .8, 'jali': .9}
        for m in MATS.values():                      # простые материалы: средний цвет, без шума и рельефа
            t = m.node_tree; d = next((n for n in t.nodes if n.type == 'BSDF_DIFFUSE'), None)
            if d is None: continue
            col = np.array(t.nodes['BASE'].inputs[0].default_value[:3]) * .85; mix = next((n for n in t.nodes if n.type == 'VALTORGB'), None)
            if m.name in (('g_frieze', 'b_medal', 'r_medal') if not M2 else ('g_frieze', 'b_medal')): col = np.array(GOLD) * .45 + col * .4
            elif m.name == 'floor': col = np.array((.085, .036, .028) if not M2 else (.60, .58, .55))
            for n in ('Color', 'Normal'): [t.links.remove(l) for l in d.inputs[n].links]
            d.inputs['Color'].default_value = (*np.clip(col, 0, .9), 1); n = t.nodes.new('ShaderNodeNormalMap'); n.uv_map = 'bake'; t.links.new(n.outputs[0], d.inputs['Normal']); NM.append(n)
        HL = [(math.sqrt(2 / 3), 0, 1 / math.sqrt(3)), (-1 / math.sqrt(6), 1 / math.sqrt(2), 1 / math.sqrt(3)), (-1 / math.sqrt(6), -1 / math.sqrt(2), 1 / math.sqrt(3))]
        for k in ONLY:
            for b, v in enumerate(HL):
                for n in NM: n.inputs['Color'].default_value = (*[x * .5 + .5 for x in v], 1)
                I = target(JO[k], res[k] // LDIV, 'l'); B.use_pass_direct = B.use_pass_indirect = True; B.use_pass_color = False; bpy.ops.object.bake(type='DIFFUSE'); store(I, f'{k}_light{b}')
    for k, o in JO.items():                          # наружу — только точки, нормали и одна развёртка
        gold = [m.name in GOLD_SET for m in o.data.materials]; mi = np.empty(len(o.data.polygons), int); o.data.polygons.foreach_get('material_index', mi); g_ = np.array(gold)[mi]; o.data.materials.clear()
        for nm in ('temple', 'temple_gold'): o.data.materials.append(bpy.data.materials.get(nm) or bpy.data.materials.new(nm))
        o.data.polygons.foreach_set('material_index', g_.astype('i4')); o.data.uv_layers.remove(o.data.uv_layers['detail']); o.data.update()
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in JO.values()]
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'temple.glb'), use_selection=True, export_yup=True, export_apply=False, export_texcoords=True, export_normals=True, export_materials='EXPORT', export_animations=False); log('готово', os.path.getsize(os.path.join(OUT, 'temple.glb')) // 1024, 'КБ')
if MODE == 'pano':                                  # панорама зала из середины — для отражений; яркость та же, что у текстур (EXP в temple_mix.py)
    SC.cycles.samples = int(A[2]); SC.cycles.use_denoising = True; SC.render.resolution_x, SC.render.resolution_y = 2048, 1024; SC.view_settings.exposure = math.log2(float(A[3]))
    cam = bpy.data.cameras.new('c'); cam.type = 'PANO'; cam.panorama_type = 'EQUIRECTANGULAR'; co = bpy.data.objects.new('c', cam); SC.collection.objects.link(co); SC.camera = co; co.location = (0, 0, 2.9); co.rotation_euler = (pi / 2, 0, 0)
    SC.render.image_settings.file_format = 'PNG'; SC.render.image_settings.color_mode = 'RGB'; SC.render.filepath = os.path.join(OUT, 'temple_pano.png'); bpy.ops.render.render(write_still=True); log('панорама')
