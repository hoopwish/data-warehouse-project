# 本地 Superset 演示配置（挂载到容器 /app/pythonpath/superset_config.py）
# 作用：打开中文界面。Superset 6.1 默认 BABEL_DEFAULT_LOCALE="en"，
# 且官方镜像只带 .po、不带编译产物，所以前端会回退英文。
BABEL_DEFAULT_LOCALE = "zh"
LANGUAGES = {
    "en": {"flag": "us", "name": "English"},
    "zh": {"flag": "cn", "name": "简体中文"},
    "zh_TW": {"flag": "tw", "name": "繁體中文"},
}
