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
const rituals = [
  '抽签|修行|我的|免费|供奉|选一座殿|挂许愿灯|许愿树|上香|香炉|钟亭|追思堂|长明灯|供奉供品|金灯笼|上高香|祈福钟|护持名录|选择殿堂|观像|聆听诵经|修行回顾|共修小组|随喜供养|登录后回来|继续游览|为谁祈愿|还愿|随喜|查看陈列|分享日签|我的灯|语音祈愿|打坐|诵经|我的祈愿簿|供奉记录|开始聆听|结束聆听|返回首页|首页',
  '抽籤|修行|我的|免費|供奉|選一座殿|掛許願燈|許願樹|上香|香爐|鐘亭|追思堂|長明燈|供奉供品|金燈籠|上高香|祈福鐘|護持名錄|選擇殿堂|觀像|聆聽誦經|修行回顧|共修小組|隨喜供養|登入後回來|繼續遊覽|為誰祈願|還願|隨喜|查看陳列|分享日籤|我的燈|語音祈願|打坐|誦經|我的祈願簿|供奉記錄|開始聆聽|結束聆聽|返回首頁|首頁',
  'Draw|Practice|Me|Free|Offerings|Choose a hall|Wish lantern|Wishing tree|Incense|Censer|Bell tower|Memorials|Votive lamp|Make an offering|Gold lantern|Long incense|Blessing bell|Supporters|Choose a hall|Statues|Listen to chants|Practice history|Practice group|Support us|Sign in and return|Keep exploring|Pray for someone|Give thanks|Rejoice|View in scene|Share this verse|My lights|Voice prayer|Meditate|Chant|My journal|Offerings|Listen|Stop listening|Back to home|Home',
  'おみくじ|修行|記録|無料|お供え|お堂を選ぶ|願いの灯|願いの木|お香|香炉|鐘楼|追悼堂|常夜灯|お供え物|金の灯籠|長香|祈願の鐘|支援者名簿|お堂を選ぶ|拝観|読経を聴く|修行の記録|共修会|運営を支援|ログインして戻る|見学を続ける|誰かのために祈る|お礼参り|随喜|お堂で見る|今日の言葉を共有|私の灯|音声で祈る|坐禅|読経|私の祈願帳|お供えの記録|聴く|停止|ホームに戻る|ホーム',
  '제비|수행|내 정보|무료|공양|전각 선택|소원등|소원 나무|분향|향로|종각|추모관|장명등|공양 올리기|금빛 등|긴 향|기원종|후원 명단|전각 선택|존상 보기|독경 듣기|수행 기록|공동 수행|후원|로그인 후 돌아오기|계속 둘러보기|다른 이를 위한 기원|감사 기도|수희|공양 보기|오늘의 글 공유|내 등|음성 기도|좌선|독경|내 기원록|공양 기록|듣기|듣기 종료|홈으로 돌아가기|홈',
  'Xin xăm|Tu tập|Tôi|Miễn phí|Cúng dường|Chọn điện|Treo đèn|Cây ước nguyện|Thắp hương|Lư hương|Gác chuông|Tưởng niệm|Đèn trường minh|Lễ vật|Đèn vàng|Hương dài|Chuông cầu an|Người hộ trì|Chọn điện|Ngắm tượng|Nghe tụng kinh|Lịch sử tu tập|Nhóm cộng tu|Ủng hộ|Đăng nhập và trở lại|Tiếp tục tham quan|Cầu cho ai|Tạ nguyện|Tùy hỷ|Xem lễ vật|Chia sẻ lời hay|Đèn của tôi|Cầu nguyện bằng giọng nói|Tọa thiền|Tụng kinh|Sổ nguyện|Lịch sử cúng dường|Nghe|Dừng nghe|Về trang chủ|Trang chủ',
  'เสี่ยงเซียมซี|ปฏิบัติ|ของฉัน|ฟรี|บูชา|เลือกวิหาร|แขวนโคม|ต้นไม้อธิษฐาน|จุดธูป|กระถางธูป|หอระฆัง|รำลึก|ตะเกียงบูชา|ถวายของ|โคมทอง|ธูปยาว|ระฆังขอพร|ผู้สนับสนุน|เลือกวิหาร|ชมองค์พระ|ฟังสวดมนต์|ประวัติการปฏิบัติ|กลุ่มปฏิบัติ|สนับสนุน|เข้าสู่ระบบแล้วกลับมา|ชมต่อ|ขอพรให้ผู้อื่น|ขอบคุณ|อนุโมทนา|ดูของถวาย|แชร์ข้อคิด|โคมของฉัน|อธิษฐานด้วยเสียง|นั่งสมาธิ|สวดมนต์|สมุดอธิษฐาน|รายการถวาย|เริ่มฟัง|หยุดฟัง|กลับหน้าหลัก|หน้าหลัก',
  'संदेश|साधना|मैं|निःशुल्क|अर्पण|कक्ष चुनें|मन्नत का दीप|कामना वृक्ष|धूप|धूपदान|घंटाघर|स्मृति कक्ष|अखंड दीप|भेंट चढ़ाएँ|स्वर्ण दीप|दीर्घ धूप|प्रार्थना घंटी|सहयोगी|कक्ष चुनें|दर्शन|पाठ सुनें|साधना का लेखा|साधना समूह|सहयोग करें|लॉग इन करके लौटें|भ्रमण जारी रखें|किसके लिए|आभार|अनुमोदना|भेंट देखें|संदेश साझा करें|मेरे दीप|बोलकर प्रार्थना|ध्यान|पाठ|प्रार्थना पुस्तिका|अर्पण का लेखा|सुनें|रोकें|मुखपृष्ठ पर जाएँ|होम',
  'Pesan|Latihan|Saya|Gratis|Persembahan|Pilih aula|Lentera doa|Pohon harapan|Dupa|Pedupaan|Menara lonceng|Peringatan|Pelita abadi|Beri persembahan|Lentera emas|Dupa panjang|Lonceng doa|Pendukung|Pilih aula|Arca|Dengarkan doa|Riwayat latihan|Grup latihan|Dukung kami|Masuk dan kembali|Lanjutkan kunjungan|Doa untuk|Bersyukur|Bersukacita|Lihat|Bagikan pesan|Pelita saya|Doa suara|Meditasi|Baca doa|Catatan doa|Riwayat persembahan|Dengarkan|Berhenti|Kembali ke beranda|Beranda',
  'Pesanan|Amalan|Saya|Percuma|Persembahan|Pilih dewan|Tanglung doa|Pokok hajat|Colok|Bekas colok|Menara loceng|Peringatan|Pelita abadi|Beri persembahan|Tanglung emas|Colok panjang|Loceng doa|Penyokong|Pilih dewan|Arca|Dengar bacaan|Sejarah amalan|Kumpulan amalan|Sokong kami|Log masuk dan kembali|Teruskan lawatan|Doa untuk|Bersyukur|Bersukacita|Lihat|Kongsi pesanan|Pelita saya|Doa suara|Meditasi|Bacaan|Catatan doa|Rekod persembahan|Dengar|Berhenti|Kembali ke laman utama|Utama',
  'Bunot|Gawain|Ako|Libre|Handog|Pumili ng bulwagan|Parol ng hiling|Puno ng hiling|Insenso|Lalagyan|Kampanaryo|Alaala|Ilaw ng panata|Maghandog|Gintong parol|Mahabang insenso|Kampana ng dasal|Tagasuporta|Pumili ng bulwagan|Mga rebulto|Makinig sa dasal|Tala ng gawain|Pangkat|Suportahan kami|Mag-login at bumalik|Magpatuloy|Ipagdasal|Magpasalamat|Makigalak|Tingnan|Ibahagi|Aking ilaw|Dasal sa boses|Magnilay|Pagbigkas|Aking tala|Mga handog|Makinig|Itigil|Bumalik sa simula|Simula',
].map((line) => line.split('|'))
const casting = [
  '开启摇一摇|关闭摇一摇|音效开|音效关|可摇动手机，也可点下方按钮|请允许访问运动传感器|正在等待传感器|轻摇手机一次，抽出一支签|未获授权，请点按钮抽签|未检测到动作，请点按钮抽签|正在出签|摇签与掷筊|摇一支签|只掷筊|再摇一次|掷筊确认|返回签筒|主题|问题|选填，不上传|原创文字，供自我整理，不预测现实结果。|先掷筊，再读签。|平安|健康|学业|事业|姻缘|家人|追思',
  '開啟搖一搖|關閉搖一搖|音效開|音效關|可搖動手機，也可點下方按鈕|請允許存取動作感測器|正在等待感測器|輕搖手機一次，抽出一支籤|未獲授權，請點按鈕抽籤|未偵測到動作，請點按鈕抽籤|正在出籤|搖籤與擲筊|搖一支籤|只擲筊|再搖一次|擲筊確認|返回籤筒|主題|問題|選填，不上傳|原創文字，供自我整理，不預測現實結果。|先擲筊，再讀籤。|平安|健康|學業|事業|姻緣|家人|追思',
  'Enable shake|Stop shake|Sound on|Sound off|Shake your phone or tap below.|Allow motion access.|Waiting for the sensor…|Shake once to draw a stick.|Motion denied. Tap to draw.|No motion data. Tap to draw.|Drawing…|Oracle sticks|Draw a stick|Toss only|Draw again|Toss blocks|Back to the jar|Topic|Question|Private, optional|For reflection only. These words do not predict outcomes.|Toss the blocks before reading.|Peace|Health|Studies|Career|Love|Family|Remembrance',
  'シェイクを有効に|シェイクを停止|音あり|音なし|スマホを振るか下のボタンをタップ|モーションを許可してください|センサー待機中|一度軽く振って引く|許可がありません。ボタンで引く|検出できません。ボタンで引く|抽選中|おみくじと筊杯|おみくじを引く|筊杯のみ|もう一度引く|筊杯を投げる|筒に戻る|テーマ|質問|任意・送信しません|自分を見つめるための言葉です。未来を予測しません。|筊杯を投げてから読みます。|平安|健康|学業|仕事|縁結び|家族|追悼',
  '흔들기 켜기|흔들기 끄기|소리 켜짐|소리 꺼짐|흔들거나 아래 버튼을 누르세요|동작 접근 허용|센서 대기 중|한 번 가볍게 흔들어 뽑기|권한이 없습니다. 눌러 뽑기|감지되지 않음. 눌러 뽑기|뽑는 중|제비와 신패|제비 뽑기|신패 던지기|다시 뽑기|신패로 확인|통으로 돌아가기|주제|질문|선택 사항, 전송 안 함|자기 성찰을 위한 글이며 결과를 예측하지 않습니다.|신패를 던진 뒤 읽으세요.|평안|건강|학업|직업|인연|가족|추모',
  'Bật lắc|Tắt lắc|Có tiếng|Tắt tiếng|Lắc máy hoặc bấm bên dưới|Cho phép cảm biến chuyển động|Đợi cảm biến|Lắc nhẹ một lần để xin xăm|Chưa cấp quyền. Bấm để rút|Không có dữ liệu. Bấm để rút|Đang rút|Xin xăm và gieo đài|Rút một thẻ|Chỉ gieo đài|Rút lại|Gieo đài|Về ống thẻ|Chủ đề|Câu hỏi|Không bắt buộc, không gửi|Chỉ để suy ngẫm, không dự đoán kết quả.|Gieo đài trước khi đọc.|Bình an|Sức khỏe|Học tập|Công việc|Tình duyên|Gia đình|Tưởng nhớ',
  'เปิดการเขย่า|ปิดการเขย่า|เปิดเสียง|ปิดเสียง|เขย่าหรือแตะปุ่มด้านล่าง|อนุญาตการเคลื่อนไหว|รอเซนเซอร์|เขย่าเบา ๆ หนึ่งครั้ง|ไม่ได้รับอนุญาต แตะเพื่อสุ่ม|ไม่พบข้อมูล แตะเพื่อสุ่ม|กำลังสุ่ม|เซียมซีและปวย|เขย่าเซียมซี|โยนปวย|เขย่าอีกครั้ง|โยนปวยยืนยัน|กลับไปที่กระบอก|หัวข้อ|คำถาม|ไม่บังคับ ไม่อัปโหลด|เพื่อทบทวนตนเอง ไม่ใช่คำทำนาย|โยนปวยก่อนอ่าน|สงบสุข|สุขภาพ|การเรียน|อาชีพ|ความรัก|ครอบครัว|รำลึก',
  'हिलाना चालू करें|हिलाना बंद करें|आवाज़ चालू|आवाज़ बंद|फ़ोन हिलाएँ या नीचे दबाएँ|मोशन की अनुमति दें|सेंसर की प्रतीक्षा है|एक बार हल्के से हिलाएँ|अनुमति नहीं। बटन दबाएँ|सिग्नल नहीं। बटन दबाएँ|निकाल रहे हैं|पर्ची और लकड़ी के टुकड़े|पर्ची निकालें|सिर्फ़ टुकड़े उछालें|फिर निकालें|टुकड़े उछालें|वापस जाएँ|विषय|प्रश्न|वैकल्पिक, अपलोड नहीं होगा|केवल आत्मचिंतन के लिए, भविष्यवाणी नहीं।|पहले टुकड़े उछालें, फिर पढ़ें।|शांति|स्वास्थ्य|पढ़ाई|करियर|प्रेम|परिवार|स्मरण',
  'Aktifkan guncang|Matikan guncang|Suara aktif|Suara mati|Guncang atau ketuk di bawah|Izinkan sensor gerak|Menunggu sensor|Guncang pelan sekali|Izin ditolak. Ketuk untuk mengambil|Tidak ada data. Ketuk untuk mengambil|Mengambil…|Undi dan lempar balok|Ambil stik|Lempar balok saja|Ambil lagi|Lempar balok|Kembali ke tabung|Topik|Pertanyaan|Opsional, tidak dikirim|Untuk refleksi, bukan ramalan.|Lempar balok sebelum membaca.|Damai|Kesehatan|Belajar|Karier|Cinta|Keluarga|Kenangan',
  'Aktifkan goncang|Matikan goncang|Bunyi hidup|Bunyi mati|Goncang atau tekan di bawah|Benarkan sensor gerakan|Menunggu sensor|Goncang perlahan sekali|Tiada kebenaran. Tekan untuk cabut|Tiada data. Tekan untuk cabut|Mencabut…|Cabut batang dan baling blok|Cabut batang|Baling blok sahaja|Cabut lagi|Baling blok|Kembali ke bekas|Topik|Soalan|Pilihan, tidak dihantar|Untuk renungan, bukan ramalan.|Baling blok sebelum membaca.|Aman|Kesihatan|Pelajaran|Kerjaya|Cinta|Keluarga|Kenangan',
  'I-on ang pag-alog|I-off ang pag-alog|May tunog|Walang tunog|Ialog o pindutin sa ibaba|Payagan ang motion sensor|Naghihintay ng sensor|Ialog nang marahan nang isang beses|Walang pahintulot. Pindutin para bumunot|Walang datos. Pindutin para bumunot|Bumubunot…|Bunot at paghagis|Bumunot|Ihagis lang|Bumunot muli|Ihagis ang bloke|Bumalik sa sisidlan|Paksa|Tanong|Opsyonal, hindi ipapadala|Para sa pagninilay, hindi sa panghuhula.|Ihagis muna ang bloke bago basahin.|Kapayapaan|Kalusugan|Pag-aaral|Karera|Pag-ibig|Pamilya|Alaala',
].map(line => line.split('|'))
const libraryText = {
  '当前优先显示已装备的服饰，卸下后显示所选形象。': [
    '目前優先顯示已裝備的服飾，卸下後顯示所選形象。',
    'Remove the equipped outfit to show your selected avatar.',
  ],
  '随地区': ['隨地區', 'By region'],
  '玉兰青荷': ['玉蘭青荷', 'Qinghe'],
  '松风行客': ['松風行客', 'Xingke'],
  '梅枝听愿': ['梅枝聽願', 'Meizhi'],
  '晴岚问候': ['晴嵐問候', 'Qinglan'],
  '金穗捧莲': ['金穗捧蓮', 'Jinsui'],
  '竹影远行': ['竹影遠行', 'Zhuying'],
  '绛红静祷': ['絳紅靜禱', 'Jianghong'],
  '花篮长者': ['花籃長者', 'Elder'],
  '中国': ['中國', 'China'],
  '日本': ['日本', 'Japan'],
  '韩国': ['韓國', 'Korea'],
  '泰国': ['泰國', 'Thailand'],
  '越南': ['越南', 'Vietnam'],
  '印度': ['印度', 'India'],
  '印度尼西亚': ['印度尼西亞', 'Indonesia'],
  '自定义': ['自訂', 'Custom'],
  '返回祈福堂': ['返回祈福堂', 'Back to the prayer hall'],
  '祈福时间': ['祈福時間', 'Prayer time'],
  '游园与活动': ['遊園與活動', 'Explore and join events'],
  '殿堂与小景': ['殿堂與小景', 'Halls and landmarks'],
  '心愿与记录': ['心願與紀錄', 'Wishes and records'],
  '账号与说明': ['帳號與說明', 'Account and help'],
  '供奉 · 模拟体验，不扣款': ['供奉 · 模擬體驗，不扣款', 'Offerings · Simulation, no charge'],
  '供奉 · 测试付款': ['供奉 · 測試付款', 'Offerings · Test payment'],
  '当前设备无法预览人物': ['目前裝置無法預覽人物', 'Avatar preview unavailable on this device'],
}
export function label(str, lang) {
  if (lang && Object.hasOwn(libraryText, str)) return libraryText[str][lang === 1 ? 0 : 1]
  const cast = casting[0].indexOf(str)
  if (cast !== -1) return casting[lang]?.[cast] ?? str
  if (!lang) return str
  const item = rituals[0].indexOf(str)
  if (item !== -1) return rituals[lang]?.[item] ?? str
  const i = keys.indexOf(str)
  return translations[lang - 1]?.[i] || translations[1][i] || str
}
export function localize(root, lang) {
  if (!lang) return
  for (const control of root.querySelectorAll(
    'button,label,h1,h2,#mic span,.rite-cell>small,.book-actions span,summary',
  )) {
    if (control.matches('.prayer-book>h2:first-child,.memorial-visit h2,.tablet h2,.note h2,[data-person]'))
      continue
    for (const node of control.childNodes) {
      if (node.nodeType !== 3 || !node.textContent.trim()) continue
      const previous = node.textContent.trim()
      node.textContent = previous === '祈祷回应　·　六殿' ? label('祈祷回应', lang) : label(previous, lang)
    }
    if (control.ariaLabel) control.ariaLabel = label(control.ariaLabel, lang)
  }
}
