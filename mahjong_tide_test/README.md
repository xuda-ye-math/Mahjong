# 月下潮声 · 结算测试版 0.1

在项目的 Godot 编辑器中打开 mahjong_tide_test/settlement/Result.tscn，按 F6 独立运行。左右方向键和「下一局」切换三档示例，移动鼠标查看视差，点击左下角明细。场景不会替换主菜单或对局流程。

本目录必须位于 project.godot 同级。测试版包含 31 套皮肤、三档立绘与示例数据。可在脚本中参照 sample 调用 set_result，skin 取值见 skins.txt。测试完毕可以直接移除整个 mahjong_tide_test 目录。请在发布正式版前移除未使用的测试资产。

命令行自检（先完成资源导入）

    godot --headless --script res://mahjong_tide_test/test.gd

字体授权见 settlement/OFL.txt。仅供项目内部测试，公开发布前需核实素材授权。
