"""Build the native customer English catalogue from the independent H5 checkout."""
from pathlib import Path
import json

app = Path(__file__).resolve().parents[1]
root = app.parents[1]
catalogue = json.loads((app.parent / 'web-h5/src/i18n/en.json').read_text())
folders = [app / 'DongFangApp', *(root / 'packages' / name for name in
           ['chat-native', 'growth-native', 'localization/native', 'profile-native', 'service-journey-native'])]
text = '\n'.join(file.read_text() for folder in folders for file in folder.rglob('*.swift'))
strings = {key: value for key, value in catalogue.items() if key and key in text}
strings.update({
    '轻量阅读':'Reading mode', '3D 观像':'3D view', '浏览方式':'Display mode', '心经节选':'Heart Sutra excerpt',
    '平安祈愿文':'Prayer for peace',
    '邮箱验证码登录':'Sign in with an email code', '开启新消息提醒':'Enable message alerts',
    '关闭消息提醒':'Disable message alerts', '打开对话':'Open conversation',
    '问玄':'Ask Xuan', '商城':'Shop', '对话':'Chats', '首页':'Home', '我的':'Account',
    '跟随系统时自动选择简体或繁体中文，其他系统语言使用简体中文。':
        'System mode follows your Chinese language preference and otherwise uses Simplified Chinese.',
    '账号与安全':'Account & security', '找回密码':'Reset password', '用户协议':'Terms of service',
    '隐私政策':'Privacy policy', '加载验证码':'Load verification image', '选择文件':'Choose file',
    '输入消息':'Message', '查看更早消息':'Show earlier messages', '录制语音':'Record audio',
    '视频通话':'Video call', '语音通话':'Audio call', '系统公告':'Announcements', '添加附件':'Add attachment',
    '更换图片验证码':'New verification image', '发送后图片会更新，提交前请输入新图片验证码。':
        'The image will change. Enter the new verification code before submitting.'
})
strings.update(json.loads((app / 'scripts/native-en.json').read_text()))
(app / 'DongFangApp/Resources/en.json').write_text(json.dumps(strings,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
print(f'{len(strings)} customer English messages')
