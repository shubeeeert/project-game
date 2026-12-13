"""Обучение компактных генеративных моделей для Godot-проекта.

Вход: data/generation/training_floors.json (собирается tools/export_training_data.gd).
Выход: data/generation/ai_models.json — веса моделей, которые движок
использует для детерминированного inference на GDScript.

Модели (малые MLP, обучение numpy, без внешних ML-фреймворков):
  structure — conditional latent decoder: z + параметры этажа -> число комнат,
              длина позвоночника, циклы (6 -> 16 -> 16 -> 3, sigmoid);
  shape     — форма комнаты: 10 признаков -> 8 классов normal/big/long-h/
              long-v/4 L-ориентации (10 -> 16 -> 16 -> 8, softmax);
  tile      — плотность препятствий одного блока 13x7: 10 признаков блока ->
              доля заполнения [0,1] (10 -> 16 -> 16 -> 1, sigmoid). GDScript
              вызывает модель отдельно для каждого занятого блока big/long/L;
  enemy     — политика размещения: признаки клетки -> вероятность врага
              (8 -> 8 -> 4 -> 1, sigmoid).

Метки снимаются с детерминированного учителя (shape_assigner + teacher
interior), а не с самих ИИ-моделей. inference дешёвый: shape вызывается один
раз на комнату, tile — максимум 4 раза (по числу блоков).

Запуск: python tools/train_ai_models.py
"""

import json
import math
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "generation" / "training_floors.json"
DST = ROOT / "data" / "generation" / "ai_models.json"

# Блок — базовая комната 13x7. Внутренняя область без стен: 11 x 5.
BLOCK_WIDTH, BLOCK_HEIGHT = 13, 7
INNER_X0, INNER_X1 = 1, BLOCK_WIDTH - 2
INNER_Y0, INNER_Y1 = 1, BLOCK_HEIGHT - 2
MAX_BLOCK_OBSTACLES = 10

# Порядок фиксирован индексами уже обученной модели.
ROOM_TYPES = [
    "START", "NORMAL", "TREASURE", "BOSS", "SHOP",
]
ROOM_TYPE_INDEX = {room_type: index for index, room_type in enumerate(ROOM_TYPES)}
SIDE_BITS = {"north": 1, "south": 2, "west": 4, "east": 8}
SHAPE_CLASSES = 8


def is_obstacle(tile):
    return int(tile) in (2, 3, 4)  # OBSTACLE, PIT, SPIKE


def room_type_index(room_type):
    if room_type not in ROOM_TYPE_INDEX:
        raise ValueError(f"unsupported room type: {room_type}")
    return ROOM_TYPE_INDEX[room_type]


def door_mask(sides):
    mask = 0
    for side in sides:
        mask |= SIDE_BITS.get(side, 0)
    return mask


def tile_class(tile):
    t = int(tile)
    # Совпадает с generation_types.gd и ai_cell_picker.gd:
    # TILE_FLOOR=0, TILE_SPAWN_POINT=8 -> класс 1; OBSTACLE=2 -> 2; PIT/SPIKE=3,4 -> 3; PEDESTAL=7 -> 4.
    if t in (0, 8):
        return 1
    if t == 2:
        return 2
    if t in (3, 4):
        return 3
    if t == 7:
        return 4
    return 0


def room_size(room):
    grid = room.get("tiles", [])
    height = int(room.get("height", len(grid)))
    width = int(room.get("width", len(grid[0]) if grid else BLOCK_WIDTH))
    return max(1, width), max(1, height)


def block_obstacle_target(room, index):
    counts = room.get("block_obstacles", [])
    if index < len(counts):
        return min(1.0, max(0.0, float(counts[index]) / float(MAX_BLOCK_OBSTACLES)))
    # Запасной путь: считаем по тайлам, если экспорт не прислал метку.
    grid = room.get("tiles", [])
    blocks = room.get("shape_blocks", [])
    if index >= len(blocks):
        return 0.0
    bx, by = blocks[index]
    count = 0
    for y in range(by * BLOCK_HEIGHT + INNER_Y0, by * BLOCK_HEIGHT + INNER_Y1 + 1):
        for x in range(bx * BLOCK_WIDTH + INNER_X0, bx * BLOCK_WIDTH + INNER_X1 + 1):
            if 0 <= y < len(grid) and 0 <= x < len(grid[y]) and is_obstacle(grid[y][x]):
                count += 1
    return min(1.0, float(count) / float(MAX_BLOCK_OBSTACLES))


def shape_features(room, rec):
    provided = room.get("shape_features", [])
    if len(provided) == 10:
        return [float(v) for v in provided]
    # Датасеты до появления десятого признака содержали 9 значений
    # (floor, difficulty, type, degree, depth, z[0..3]).
    if len(provided) == 9:
        return [float(v) for v in provided] + [1.0]
    latent = [float(v) for v in room.get("layout_latent", rec.get("z", []))]
    latent += [0.0] * (4 - len(latent))
    return [
        min(1.0, float(rec.get("floor_index", 1)) / 4.0),
        min(1.0, float(rec.get("difficulty", 1.0)) / 3.0),
        room_type_index(room["type"]) / 10.0,
        0.0,
        0.0,
        latent[0], latent[1], latent[2], latent[3],
        1.0,
    ]


def tile_features(room, rec, index, count):
    latent = [float(v) for v in room.get("layout_latent", rec.get("z", []))]
    latent += [0.5] * max(0, 4 - len(latent))
    density_class = int(room.get("layout_density_class", 2))
    latent_val = latent[1]
    if index > 0 and len(latent) > 0:
        latent_val = latent[(index + 1) % len(latent)]
        density_class = max(0, min(4, int(latent_val * 5.0)))
    return [
        room_type_index(room["type"]) / 10.0,
        door_mask(room.get("sides", [])) / 15.0,
        min(1.0, float(rec.get("difficulty", 1.0)) / 3.0),
        float(room.get("shape_class", 0)) / float(SHAPE_CLASSES),
        float(index) / float(max(1, count - 1)),
        float(count) / 4.0,
        float(max(0, min(4, density_class))) / 4.0,
        latent_val,
        min(1.0, float(rec.get("floor_index", 1)) / 4.0),
        1.0 if count > 1 else 0.0,
    ]


def enemy_features(room, rec, x, y, entrances):
    grid = room["tiles"]
    width, height = room_size(room)
    dist = min((abs(x - sx) + abs(y - sy) for sx, sy in entrances), default=12)
    near = 0
    for ny in range(max(0, y - 1), min(height, y + 2)):
        for nx in range(max(0, x - 1), min(width, x + 2)):
            if tile_class(grid[ny][nx]) in (2, 3):
                near += 1
    return [
        room_type_index(room["type"]) / 10.0,
        min(1.0, float(rec.get("difficulty", 1.0)) / 3.0),
        x / float(max(1, width - 1)),
        y / float(max(1, height - 1)),
        len(room.get("sides", [])) / 4.0,
        min(1.0, dist / 12.0),
        tile_class(grid[y][x]) / 4.0,
        near / 9.0,
    ]


class MLP:
    def __init__(self, sizes, activations, seed):
        self.sizes = sizes
        self.activations = activations
        rng = np.random.default_rng(seed)
        self.params = []
        for i in range(len(sizes) - 1):
            w = rng.normal(0.0, math.sqrt(2.0 / sizes[i]), size=(sizes[i + 1], sizes[i]))
            b = np.zeros(sizes[i + 1], dtype=np.float64)
            self.params.append([w, b])

    @staticmethod
    def _apply(z, act):
        if act == "relu":
            return np.maximum(z, 0.0)
        if act == "sigmoid":
            return 1.0 / (1.0 + np.exp(-np.clip(z, -30, 30)))
        if act == "softmax":
            e = np.exp(z - np.max(z, axis=-1, keepdims=True))
            return e / np.sum(e, axis=-1, keepdims=True)
        return z

    def forward(self, x):
        out = x
        for i, (w, b) in enumerate(self.params):
            out = self._apply(out @ w.T + b, self.activations[i])
        return out

    def to_dict(self):
        layers = []
        for (w, b), act in zip(self.params, self.activations):
            layers.append({
                "activation": act,
                "w": [[round(float(v), 6) for v in row] for row in w],
                "b": [round(float(v), 6) for v in b],
            })
        return {"layers": layers}


def train(model, x, y, loss_type, epochs=80, batch=2048, lr=0.01, seed=0, pos_weight=1.0):
    rng = np.random.default_rng(seed)
    m = [np.zeros_like(p) for layer in model.params for p in layer]
    v = [np.zeros_like(p) for layer in model.params for p in layer]
    b1, b2, eps = 0.9, 0.999, 1e-8
    n = x.shape[0]
    step = 0
    for ep in range(epochs):
        # Косинусное затухание шага для точной сходимости без осцилляций.
        cur_lr = lr * (0.15 + 0.85 * 0.5 * (1.0 + math.cos(math.pi * ep / max(1, epochs))))
        perm = rng.permutation(n)
        for start in range(0, n, batch):
            idx = perm[start:start + batch]
            xb, yb = x[idx], y[idx]
            activations = [xb]
            zs = []
            out = xb
            for wi, (w, b) in enumerate(model.params):
                z = out @ w.T + b
                zs.append(z)
                out = MLP._apply(z, model.activations[wi])
                activations.append(out)
            if loss_type == "bce":
                # Точный градиент BCE с sigmoid на выходе: dL/dz = (out - y) * sample_weight.
                # Для редких классов (enemy) применяем pos_weight на положительные метки.
                if pos_weight != 1.0:
                    w_sample = np.where(yb > 0.5, pos_weight, 1.0)
                    grad = (out - yb) * w_sample / max(1, xb.shape[0])
                else:
                    grad = (out - yb) / max(1, xb.shape[0])
            elif loss_type == "softmax":
                grad = (out - yb) / xb.shape[0]
            else:
                grad = 2.0 * (out - yb) / max(1, xb.shape[0])
            grads = []
            for li in range(len(model.params) - 1, -1, -1):
                act = model.activations[li]
                if act == "relu":
                    grad = grad * (zs[li] > 0)
                elif act == "sigmoid":
                    if li == len(model.params) - 1 and loss_type == "bce":
                        # Для BCE производная sigmoid уже сократилась аналитически.
                        pass
                    elif li == len(model.params) - 1:
                        grad = grad * out * (1.0 - out)
                    else:
                        grad = grad * activations[li + 1] * (1.0 - activations[li + 1])
                gb = np.sum(grad, axis=0)
                gw = grad.T @ activations[li]
                grads.append((gw, gb))
                grad = grad @ model.params[li][0]
            step += 1
            flat = [p for layer in model.params for p in layer]
            gflat = [g for pair in reversed(grads) for g in pair]
            bc1 = 1.0 - b1 ** step
            bc2 = 1.0 - b2 ** step
            for i, (p, g) in enumerate(zip(flat, gflat)):
                m[i] = b1 * m[i] + (1 - b1) * g
                v[i] = b2 * v[i] + (1 - b2) * g * g
                p -= cur_lr * (m[i] / bc1) / (np.sqrt(v[i] / bc2) + eps)
    return model


def main():
    with open(SRC, encoding="utf-8") as f:
        data = json.load(f)
    floors = data["floors"]
    declared_types = data.get("room_types")
    if declared_types is not None and list(declared_types) != ROOM_TYPES:
        raise ValueError(f"unexpected training room_types metadata: {declared_types}")
    for floor_number, rec in enumerate(floors, start=1):
        for room_number, room in enumerate(rec["rooms"]):
            room_type = room.get("type")
            if room_type not in ROOM_TYPE_INDEX:
                raise ValueError(
                    f"unsupported room type {room_type!r} "
                    f"(floor record {floor_number}, room {room_number})"
                )
    print(f"training records: {len(floors)}")

    # --- structure: 6 -> 16 -> 16 -> 3 ---
    # Цель нормируется внутри диапазона конкретного этажа: 15-25, 30-40,
    # 45-55 и 60 комнат. Так одна модель обслуживает и обычные, и бесконечные
    # этажи, а inference умножает выход на min/max из tuning.
    sx, sy = [], []
    for rec in floors:
        min_rooms = float(rec.get("min_rooms", 9))
        max_rooms = float(rec.get("max_rooms", 21))
        room_span = max(1.0, max_rooms - min_rooms)
        spine_cap = float(rec.get("spine_cap", rec.get("spine_length", 10)))
        spine_span = max(1.0, spine_cap - 2.0)
        sx.append([min(1.0, rec["floor_index"] / 4.0),
                   min(1.0, float(rec["difficulty"]) / 3.0)]
                  + [float(v) for v in rec["z"]])
        sy.append([
            min(1.0, max(0.0, (float(rec["target_rooms"]) - min_rooms) / room_span)),
            min(1.0, max(0.0, (float(rec["spine_length"]) - 2.0) / spine_span)),
            1.0 if rec["allow_loops"] else 0.0,
        ])
    structure = MLP([6, 16, 16, 3], ["relu", "relu", "sigmoid"], seed=1)
    sx_arr, sy_arr = np.asarray(sx), np.asarray(sy)
    train(structure, sx_arr, sy_arr, "mse", epochs=180, batch=64, lr=0.015)
    s_mae = float(np.mean(np.abs(structure.forward(sx_arr) - sy_arr)))
    print(f"structure trained (6->16->16->3, mae={s_mae:.4f})")

    # --- shape: 10 -> 16 -> 16 -> 8 ---
    shx, shy = [], []
    shape_counts = [0] * SHAPE_CLASSES
    for rec in floors:
        for room in rec["rooms"]:
            label = max(0, min(SHAPE_CLASSES - 1, int(room.get("shape_class", 0))))
            one_hot = [0.0] * SHAPE_CLASSES
            one_hot[label] = 1.0
            shx.append(shape_features(room, rec))
            shy.append(one_hot)
            shape_counts[label] += 1
    shape_net = MLP([10, 16, 16, SHAPE_CLASSES], ["relu", "relu", "softmax"], seed=4)
    shx_arr, shy_arr = np.asarray(shx), np.asarray(shy)
    train(shape_net, shx_arr, shy_arr, "softmax",
          epochs=200, batch=1024, lr=0.015)
    sh_acc = float(np.mean(np.argmax(shape_net.forward(shx_arr), axis=1) == np.argmax(shy_arr, axis=1)))
    print(f"shape trained ({len(shx)} rooms, acc={sh_acc:.4f}, distribution={shape_counts})")

    # --- tile: 10 -> 16 -> 16 -> 1 (плотность одного блока) ---
    tx, ty = [], []
    tile_rooms = 0
    tile_blocks = 0
    for rec in floors:
        for room in rec["rooms"]:
            if room.get("type") != "NORMAL":
                continue
            blocks = room.get("shape_blocks", [[0, 0]])
            count = max(1, len(blocks))
            for index in range(count):
                tx.append(tile_features(room, rec, index, count))
                ty.append([block_obstacle_target(room, index)])
                tile_blocks += 1
            tile_rooms += 1
    tile_net = MLP([10, 16, 16, 1], ["relu", "relu", "sigmoid"], seed=2)
    tx_arr, ty_arr = np.asarray(tx), np.asarray(ty)
    train(tile_net, tx_arr, ty_arr, "bce",
          epochs=140, batch=512, lr=0.012)
    t_mae = float(np.mean(np.abs(tile_net.forward(tx_arr) - ty_arr))) * MAX_BLOCK_OBSTACLES
    print(f"tile trained ({tile_rooms} rooms / {tile_blocks} blocks, mae_obstacles={t_mae:.3f})")

    # --- enemy: 8 -> 8 -> 4 -> 1 ---
    ex, ey = [], []
    enemy_samples = 0
    pos_samples = 0
    for rec in floors:
        for room in rec["rooms"]:
            if room.get("type") != "NORMAL":
                continue
            grid = room.get("tiles", [])
            if not grid:
                continue
            width, height = room_size(room)
            entrances = [tuple(int(v) for v in cell) for cell in room.get("entrance_cells", [])]
            reserved = set(entrances)
            enemy_cells = set(tuple(int(v) for v in cell) for cell in room.get("enemies", []))
            if not enemy_cells:
                continue
            for y in range(height):
                if y >= len(grid):
                    continue
                for x in range(width):
                    if x >= len(grid[y]):
                        continue
                    tile = int(grid[y][x])
                    # Обучаем только на проходимых клетках пола (0=FLOOR, 8=SPAWN_POINT),
                    # совпадающих с кандидатами AICellPicker.
                    if tile not in (0, 8) or (x, y) in reserved:
                        continue
                    is_pos = 1.0 if (x, y) in enemy_cells else 0.0
                    ex.append(enemy_features(room, rec, x, y, entrances))
                    ey.append(is_pos)
                    enemy_samples += 1
                    if is_pos > 0.5:
                        pos_samples += 1
    enemy_net = MLP([8, 8, 4, 1], ["relu", "relu", "sigmoid"], seed=3)
    ex_arr = np.asarray(ex)
    ey_arr = np.asarray(ey).reshape(-1, 1)
    neg_samples = max(1, enemy_samples - pos_samples)
    pw = min(10.0, float(neg_samples) / max(1.0, float(pos_samples)))
    train(enemy_net, ex_arr, ey_arr, "bce",
          epochs=60, batch=2048, lr=0.012, pos_weight=pw)
    e_preds = enemy_net.forward(ex_arr).reshape(-1)
    pos_mean = float(np.mean(e_preds[ey_arr.reshape(-1) > 0.5])) if pos_samples else 0.0
    neg_mean = float(np.mean(e_preds[ey_arr.reshape(-1) < 0.5])) if neg_samples else 0.0
    print(f"enemy trained ({enemy_samples} samples, pos={pos_samples}, pw={pw:.2f}, pos_score={pos_mean:.3f}, neg_score={neg_mean:.3f})")

    payload = {
        "version": 4,
        "models": {
            "structure": structure.to_dict(),
            "shape": shape_net.to_dict(),
            "tile": tile_net.to_dict(),
            "enemy": enemy_net.to_dict(),
        },
        "meta": {
            "source": "tools/export_training_data.gd",
            "floors": len(floors),
            "shape_rooms": len(shx),
            "shape_counts": shape_counts,
            "tile_rooms": tile_rooms,
            "tile_blocks": tile_blocks,
            "enemy_samples": enemy_samples,
            "framework": "numpy (offline), GDScript inference",
            "room_types": ROOM_TYPES,
            "room_type_index": ROOM_TYPE_INDEX,
            "feature_spec": {
                "structure": 6,
                "shape": 10,
                "tile": 10,
                "enemy": 8,
                "shape_classes": SHAPE_CLASSES,
                "tile_outputs": 1,
                "max_block_obstacles": MAX_BLOCK_OBSTACLES,
                "block_width": BLOCK_WIDTH,
                "block_height": BLOCK_HEIGHT,
            },
        },
    }
    with open(DST, "w", encoding="utf-8") as f:
        json.dump(payload, f, separators=(",", ":"))
    print(f"saved {DST} ({DST.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
