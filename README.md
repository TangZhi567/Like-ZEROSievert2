# 灰松林 GREYPINE

> 基于 Godot 4.8 的原创俯视角 3D 撤离射击 / 生存 Roguelite 原型，仅用于游戏开发技术研究。

灰松林是一款用 Godot 4.8 开发的俯视角 3D 撤离射击（Extraction Shooter）游戏原型。
在守林人营地整备装备、接取委托，选择区域出击，在随机生成的敌人与事件中搜刮物资、
完成任务，并活着走到撤离点；阵亡则丢失随身携带的全部装备。

GREYPINE is an original top-down 3D extraction shooter / survival roguelite prototype built in Godot 4.8,
made solely for game-development technical research.

## 游戏内容

- **地图**：守林人营地（48×34 m）、第四林场（270×190 m）、白塔镇（264×190 m，含雪地与白塔研究所 180×140 m）、营地外环安全区
- **枪械与装备**：12 把枪、22 种配件、8 种弹药；武器磨损与卡壳、工作台维修；近战工具（直刀 / 短柄斧 / 撬棍 / 工兵铲）
- **生存与状态**：生命、流血、骨折、辐射、饱食、水分、体力、护甲；辐射热点与盖革计数器
- **敌人与阵营**：掠夺者（巡逻 / 警戒 / 搜索 / 交战 / 掩体 / 压制 / 手雷 / 狙击手）、变异猎犬与变异体（游荡者 / 尖啸者 / 巨怪）、白塔守备队、研究所逃兵——四方阵营互相交战；两名首领（灰獾、白鸦）
- **主线与任务**：十章主线、两个结局；约 52 个支线任务 + 每日 3 个生成合约
- **营地建设**：8 个设施可建造升级（工作台、发电机、无线电台、医疗站、净水器、熏肉架、宿营帐篷、仓库扩建），带制作配方与每日产出；6 名营地 NPC 好感互动
- **动态世界**：每天随机威胁度与事件（空投、增援、兽群、巡逻队、天气突变）；昼夜与黄昏入夜、雨 / 雷暴 / 雾 / 雪 / 晨雾；脚印、乌鸦、狙击手反光、潜行 / 被发现读数等
- **载具**：自行车、船、轨道手摇车
- **成长**：三系技能树、经验与等级

## 技术特性

- **Godot 4.8** / GDScript / Forward+；UI 以 640×360 为基准单位，3D 画面全分辨率 MSAA
- **玩法与画面分离**：玩法跑在 2D 网格上（16 px = 1 格 = 1 m），`View3D` 每帧把世界镜像成 3D 场景
- **全程序化美术与音效**：人物、野兽、12 把枪及配件、树木、房屋、家具、道具、灯光、特效均由代码生成
  （`scripts/view3d/mb.gd` 网格构造器 + `shaders/` 统一着色器），音效与贴图由 `tools/` 下的 Python 脚本生成
- **地图即场景**：`levels/*.scn` 可在 Godot 编辑器中直接查看、移动房屋和物件，游戏读取同一份数据；
  地图生成器作为烘焙工具保留（`tools/bake.ps1`）
- **画面细节**：日照与灯光规划、体积雾、胶片调色、描边、透视消隐与轮廓、弹孔 / 血迹贴花、雨雪粒子等
- **自动化测试与打包**：`scripts/tests/` 约 47 个回归场景（`tools/run_all.ps1`）；
  `tools/build_win.ps1` 一键打包 Windows x64 成品

## 运行

1. 安装 **Godot 4.8**（标准版，Forward+）。
2. 用 Godot 打开根目录的 `project.godot`，等待资源导入完成后按 **F5**。
3. 也可以双击 `启动游戏.bat`：会自动查找本机的 Godot 4.8（`GREYPINE_GODOT` 环境变量 → PATH → C–H 盘常见安装位置）；装在非常规位置时可先设置环境变量 `GREYPINE_GODOT` 指向 Godot 可执行文件。

操作与玩法见 [玩法说明](docs/玩法说明.md)；地图编辑见 [地图编辑说明](docs/地图编辑说明.md)；打包装见 [打包说明](docs/打包说明.md)。

## 许可

本项目开源，但**仅限游戏开发研究使用，不允许任何形式的商业用途**，详见 [LICENSE](LICENSE)。

- 所有图片、音频、模型、字体等资源均来源于网络，版权归各自原作者所有；
- 程序由 AI 辅助编写实现；
- 仅限游戏开发研究与学习交流，禁止商用。

This project is open source for game development research only. All resources come from the internet; the program was implemented with AI. Commercial use is NOT permitted. See [LICENSE](LICENSE).

第三方资源及引擎组件遵循各自原有的许可，详见[许可与署名](LICENSES.txt)。