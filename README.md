# 赛博观鸟器 · Cybird Watching

HoloCubic Lua 应用，内含 56 种鸟类动画和观测图鉴。当前版本 1.0.2。

## 安装与操作

将 `package` 文件夹改名为 `cybird_watching`，复制到设备的 `/sd/apps/` 下。确认入口为 `/sd/apps/cybird_watching/main.lua`，然后从启动器打开赛博观鸟器。

- 左右倾斜约一秒，随机切换鸟类。两次切换至少间隔十秒。
- 前倾约一秒打开图鉴，左右倾斜翻页，后倾返回。
- 每次操作后将设备回正。
- 短按设备 HOME 退出。连接 HID Pad（ble-main）时也可按 SELECT 或 HOME 退出，手柄仅用于退出。
- 启动时读取系统语言。中文使用简体中文界面，其他语言使用英语。观测记录保存在安装目录的 `sightings.log`，手动升级时请保留该文件。

## 重新生成动画

安装时可直接使用已有的动画文件。需要重新转换时，安装 Python 依赖并指定上游资源目录，其中应包含 `configs/bird_config.csv` 和 `birds/<id>/bundle.bin`。

```sh
python -m pip install numpy Pillow
python convert.py /path/to/resources
```

脚本会更新 `package/birds.csv` 和 `package/birds/*.cbw`。

## 致谢与许可

动画与鸟类配置来自 Mango 的 [CybirdWatching](https://github.com/Mangome/cybird-watching)，保留[上游 MIT 许可](package/LICENSE)。Noto Sans CJK 字体许可见 [SIL OFL 1.1](package/OFL-NotoSansCJK.txt)。
