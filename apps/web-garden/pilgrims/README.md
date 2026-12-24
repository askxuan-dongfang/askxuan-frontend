# 问玄·十方香客

两份网页模型源自 2026-12-24 的原创 Blender 工程「小小香客」。本地母本见工作区的 `artifacts/history/2026-12/shifang-sculpt-20261224/mini/`。日常构建直接打包本目录的 GLB，无需 Blender 或外网。保留节点名、材质名和表情键，以便衣袖和手势共用，两个角色可以分别行动。

| 模型 | 母本 SHA-256 | 网页三角面 |
| --- | --- | ---: |
| 玉兰青荷 | `275ce3a10fa4d9e5eb90ed135f88c8164a80d01371de1965eee29bfdd81b7eb0` | 24,927 |
| 松风行客 | `2ef4e0c7f63c72a0317edfffa0908c2c25f03ae90836dc810feeaa23140de1c1` | 24,973 |

需要更换母本时，从 `apps/web-garden` 使用 gltfpack 1.1.0 生成。将 `SOURCE_DIR` 指向母本目录。

```sh
for name in A01-Qinghe A02-Xingke
do
  gltfpack -i "$SOURCE_DIR/$name.glb" -o "pilgrims/$name.glb" -si 0.18 -se 0.015 -cc -ce ext -kn -km -ke -af 24 -vp 15
done
npm run build
npm test
```

检查试穿、换装留影、同房切换和动作预览。新角色编号 1 为青荷，2 为行客。0 为自定义。旧存档没有编号时根据原有装束字段保留穿搭。服务端只接受这三个编号，付费装束和修行权益仍由服务端核定。
