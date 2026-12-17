// Only localize interface copy. Never transform user messages or AI content.
const keys =
  '地图|今日签|静心|祈愿|游记|祈祷回应|语音输入|发送|重听|停止|自动朗读|清空这次对话|独立账号|更换造型|节日日历|邀请同游|同行小组|心愿墙|祈福|心愿笺|山院图录|设置|游览设置|菜单语言|应用|装束|操作说明|镜头归位|关闭|上一步|返回|点灯|敬香|敲钟|静坐|礼拜|合掌|木鱼|念珠|绕塔|追思|奉茶|共建雨廊|明灯寄语|今日一愿|山间书房|灯台|晚钟|莲池|花愿树|查看记录|开始静坐|其他动作|开始|穿这一套|随机试穿|登录|注册|独立站登录|选择地点|回山院|仅本人|匿名旅人|活动报名'.split(
    '|',
  )
const translations = [
  '地圖|今日籤|靜心|祈願|遊記|祈禱回應|語音輸入|傳送|重聽|停止|自動朗讀|清空這次對話|獨立帳號|更換造型|節日日曆|邀請同遊|同行小組|心願牆|祈福|心願箋|山院圖錄|設定|遊覽設定|選單語言|套用|裝束|操作說明|鏡頭歸位|關閉|上一步|返回|點燈|敬香|敲鐘|靜坐|禮拜|合掌|木魚|念珠|繞塔|追思|奉茶|共建雨廊|明燈寄語|今日一願|山間書房|燈台|晚鐘|蓮池|花願樹|查看紀錄|開始靜坐|其他動作|開始|穿這一套|隨機試穿|登入|註冊|獨立站登入|選擇地點|回山院|僅本人|匿名旅人|活動報名',
  'Map|Daily|Calm|Wish|Diary|Prayer response|Speak|Send|Replay|Stop|Read aloud|Clear chat|Account|Outfit|Calendar|Invite|Group|Wish wall|Blessings|Wish note|Courtyards|Settings|Settings|Language|Apply|Outfit|Controls|Center|Close|Back|Back|Lamp|Incense|Bell|Meditate|Bow|Greet|Wooden fish|Beads|Walk around|Remember|Tea|Build|Light a lamp|Daily wish|Library|Lamp stand|Bell|Pond|Wish tree|View|Meditate|Actions|Start|Wear|Shuffle|Sign in|Register|Sign in|Place|Return|Private|Anonymous|Events',
  '地図|おみくじ|瞑想|祈願|記録|祈りへの返事|音声入力|送信|再生|停止|読み上げ|会話を消去|アカウント|着替え|行事暦|招待|仲間|願いの壁|祈願|願い札|庭園一覧|設定|設定|言語|適用|装い|遊び方|視点リセット|閉じる|戻る|戻る|灯明|線香|鐘|坐禅|礼拝|合掌|木魚|数珠|巡礼|追悼|お茶|建設|灯明|今日の願い|書斎|灯台|晩鐘|池|願いの木|記録|瞑想|動作|開始|決定|おまかせ|ログイン|登録|ログイン|場所|戻る|非公開|匿名|申込',
  '지도|오늘|명상|소원|기록|기도에 대한 응답|음성 입력|보내기|다시 듣기|중지|읽어 주기|대화 지우기|계정|옷 입기|달력|초대|모임|소원 벽|축복|소원 쪽지|정원 목록|설정|설정|언어|적용|의상|도움말|시점 초기화|닫기|뒤로|뒤로|등불|향|종|명상|절|합장|목탁|염주|탑돌이|추모|차|건설|등불|오늘의 소원|서재',
  'Bản đồ|Hôm nay|Thiền|Ước|Nhật ký|Lời hồi đáp|Nói|Gửi|Nghe lại|Dừng|Đọc to|Xóa trò chuyện|Tài khoản|Trang phục|Lịch|Mời|Nhóm|Lời ước|Chúc phúc|Lời ước|Các sân|Cài đặt|Cài đặt|Ngôn ngữ|Áp dụng|Trang phục|Trợ giúp|Đặt lại|Đóng|Trở lại|Quay lại|Thắp đèn|Hương|Chuông|Thiền|Lễ|Chắp tay|Mõ|Tràng hạt|Đi vòng|Tưởng nhớ|Trà|Xây dựng|Đèn|Hôm nay|Thư phòng',
  'แผนที่|วันนี้|สมาธิ|ขอพร|บันทึก|คำตอบ|พูด|ส่ง|ฟังอีกครั้ง|หยุด|อ่านออกเสียง|ล้างแชต|บัญชี|ชุด|ปฏิทิน|เชิญ|กลุ่ม|คำอธิษฐาน|ขอพร|เขียนคำขอ|สวน|ตั้งค่า|ตั้งค่า|ภาษา|ใช้|ชุด|วิธีเล่น|มุมมอง|ปิด|ย้อนกลับ|กลับ|จุดไฟ|ธูป|ระฆัง|นั่งสมาธิ|กราบ|ไหว้|เกราะไม้|ลูกประคำ|เดิน|รำลึก|ชา|สร้าง|โคมไฟ|พรวันนี้|ห้องอ่าน',
  'नक्शा|आज|ध्यान|इच्छा|डायरी|प्रार्थना का उत्तर|बोलें|भेजें|फिर सुनें|रोकें|पढ़ें|बातचीत हटाएँ|खाता|पोशाक|कैलेंडर|निमंत्रण|समूह|कामनाएँ|प्रार्थना|कामना|आँगन|सेटिंग|सेटिंग|भाषा|लागू करें|पोशाक|मदद|दृश्य|बंद|पीछे|वापस|दीप|धूप|घंटी|ध्यान|नमन|नमस्ते|काष्ठ|माला|परिक्रमा|स्मरण|चाय|निर्माण|दीपक|आज की इच्छा|पुस्तकालय',
  'Peta|Hari ini|Hening|Doa|Jurnal|Tanggapan doa|Bicara|Kirim|Putar ulang|Stop|Bacakan|Hapus obrolan|Akun|Busana|Kalender|Undang|Grup|Dinding doa|Doa|Catatan|Taman|Setelan|Setelan|Bahasa|Terapkan|Busana|Panduan|Kamera|Tutup|Kembali|Kembali|Pelita|Dupa|Lonceng|Meditasi|Hormat|Salam|Kayu|Tasbih|Keliling|Kenang|Teh|Bangun|Pelita|Doa hari ini|Pustaka',
  'Peta|Hari ini|Tenang|Doa|Diari|Jawapan doa|Cakap|Hantar|Dengar lagi|Henti|Baca|Padam perbualan|Akaun|Pakaian|Kalendar|Jemput|Kumpulan|Dinding doa|Doa|Nota|Taman|Tetapan|Tetapan|Bahasa|Guna|Pakaian|Panduan|Kamera|Tutup|Undur|Kembali|Pelita|Dupa|Loceng|Meditasi|Hormat|Salam|Kayu|Tasbih|Keliling|Kenangan|Teh|Bina|Pelita|Doa hari ini|Pustaka',
  'Mapa|Ngayon|Tahan|Hiling|Tala|Tugon sa dasal|Magsalita|Ipadala|Ulitin|Itigil|Basahin|Burahin ang usapan|Account|Damit|Kalendaryo|Imbitahan|Pangkat|Mga hiling|Dasal|Sulat|Mga hardin|Ayos|Ayos|Wika|Gamitin|Damit|Gabay|Kamera|Isara|Balik|Balik|Ilaw|Insenso|Kampana|Meditasyon|Yuko|Saludo|Kahoy|Kuwintas|Ikot|Alaala|Tsaa|Bumuo|Ilaw|Hiling|Aklatan',
].map((line) => line.split('|'))
export function label(str, lang) {
  if (!lang) return str
  const i = keys.indexOf(str)
  return translations[lang - 1]?.[i] || translations[1][i] || str
}
export function localize(root, lang) {
  if (!lang) return
  for (const control of root.querySelectorAll('button,label,h1,h2,#mic span')) {
    for (const node of control.childNodes) {
      if (node.nodeType !== 3 || !node.textContent.trim()) continue
      const previous = node.textContent.trim()
      node.textContent = previous === '祈祷回应　·　六殿' ? label('祈祷回应', lang) : label(previous, lang)
    }
    if (control.ariaLabel) control.ariaLabel = label(control.ariaLabel, lang)
  }
}
