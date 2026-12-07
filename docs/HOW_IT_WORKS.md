# إزاي المشروع شغال (How It Works)

## الفكرة الأساسية في جملة واحدة + مسار البيانات (Architecture & Data Flow)

الموديلات البصرية الضخمة (`DINOv2` و`CLIP`) اتعلمت تشوف من مئات الملايين من الصور، فبنستخدمها كـ **"عيون ثابتة (`frozen eyes`)"** تحول صورة الورقة لقائمة أرقام (`features`) مرة واحدة، وبعدها بندرب عليها رأس تصنيف صغير وخفيف بيطلع المرض + قائمة **Conformal Prediction** (ضمان 90%) + أقرب 3 صور مشابهة.

```text
public datasets (Kaggle / HF) ─► notebooks/1 & 1b (Kaggle GPU) ─► data/features.npz + meta.csv + thumbnails
                                                                          │
                                  notebooks/2_train_and_evaluate.ipynb ◄──┘ ─► models/head.joblib, class_names.json, conformal.json
                                                                                      │
                                                      app/ai.py (frozen backbones) ◄──┘ ──► app/main.py (FastAPI) ──► web/ (AR/EN)
```

## How I ran Kaggle (إزاي شغّلنا النوتبوك على Kaggle خطوة بخطوة)

المشروع استخدم **Kaggle Kernels (GPU P100/T4)** علشان نستخرج `features` الصور بسرعة بدل ما نحمل 35,621 صورة على اللاب توب (مساحته وراماته محدودة). دي كل الخطوات والأوامر اللي استخدمناها بالضبط علشان تقدر تعيدها بنفسك:

### 1. تجهيز البيئة ومكتبة Kaggle
- عملنا `virtual environment` على Python 3.11 وثبّتنا مكتبة `kaggle` (ومعاها `six` لأن `kaggle` بتحتاجها):
```powershell
.\.venv\Scripts\python.exe -m pip install kaggle six
```
- حطّينا ملف المفتاح `kaggle.json` (اللي بتنزله من Kaggle -> Settings -> API -> Create New Token) في المسار:
  `C:\Users\User\.kaggle\kaggle.json`
  *(مهم: الملف ده سرّي ومينفعش يترفع على GitHub).*

### 2. التأكد من إن الكود شايف الحساب والداتا موجودة على Kaggle
- اختبرنا الاتصال بـ Kaggle ودوّرنا على الداتاسيتس المطلوبة (زي PlantWild وPlantVillage وPlantDoc)، وممكن برضه تشيك على الرخصة والملفات من الترمينال:
```powershell
.\.venv\Scripts\kaggle.exe datasets list -s "plantwild"
.\.venv\Scripts\kaggle.exe datasets list -s "plantdisease"
.\.venv\Scripts\kaggle.exe datasets metadata <owner/dataset> -p <folder>
```
- كل أمر `datasets list` بيبحث في Kaggle ويرجّع الـ `slug` بتاع الداتاسيت (مثلاً `elmadafri/plantwild-dataset`) وحجمها وعدد التنزيلات.

### 3. تجهيز فولدر مؤقت بره الريبو عشان الرفع
- عملنا فولدر `scratch` مؤقت (بره `plant-doctor` علشان ملفات الإعداد واللوجات متلوثش الجيت)، ونسخنا فيه `notebooks/1_data_and_features.ipynb`.
- حطّينا جواه ملف `kernel-metadata.json` اللي بيقول لـ Kaggle اسم النوتبوك، إنه عايز GPU، وإنترنت، وإيه الداتاسيتس اللي يركّبها جوه `/kaggle/input/`:
```json
{
  "id": "youssefbakir/plant-doctor-nb1-data-features",
  "title": "plant-doctor-nb1-data-features",
  "code_file": "1_data_and_features.ipynb",
  "language": "python",
  "kernel_type": "notebook",
  "is_private": "true",
  "enable_gpu": "true",
  "enable_internet": "true",
  "dataset_sources": [
    "elmadafri/plantwild-dataset",
    "emmarex/plantdisease",
    "abdulhasibuddin/plant-doc-dataset",
    "prasunroy/natural-images"
  ]
}
```

### 4. رفع النوتبوك وتشغيله على سيرفرات Kaggle
- شغلنا أمر الـ `push` وده بيرفع النوتبوك ويشغّله أوتوماتيك على GPU في الكلاود:
```powershell
.\.venv\Scripts\kaggle.exe kernels push -p "<مسار الفولدر المؤقت>"
```

### 5. متابعة التشغيل لحد ما يخلص
- بدل ما نفتح المتصفح كل شوية، كنا بنشوف الحالة من الترمينال:
```powershell
.\.venv\Scripts\kaggle.exe kernels status youssefbakir/plant-doctor-nb1-data-features
```
- الأمر ده بيرجع `running` طول ما هو شغال، و`complete` لما يخلص (أو `error` لو حصلت مشكلة فنسحب اللوج نشوف السبب).

### 6. تنزيل النتايج (`features.npz` و`meta.csv` و`thumbnails`) على اللاب توب
- أول ما بقى `complete`، سحبنا كل الملفات اللي النوتبوك طلعها + ملف اللوج `.log` بالأمر:
```powershell
.\.venv\Scripts\kaggle.exe kernels output youssefbakir/plant-doctor-nb1-data-features -p "<مسار التنزيل المؤقت>"
```
- بعدين فكّينا `thumbnails_pack.tar.gz` ونقلنا الملفات لأماكنها في المشروع:
  - `data/features.npz`، `data/meta.csv`، `data/class_table.csv`
  - `models/class_names.json`، `models/check_features.npz`، `models/versions.json`، `models/thumbnails/`
- وبكده اللاب توب مش محتاج GPU خالص في Day 2؛ التدريب هيبقى على الـ `features.npz` مباشرة في ثواني.

---

## إزاي تشغّل نوتبوك إضافة القطن والقمح (`1b_add_cotton_wheat.ipynb`) على Kaggle بالضغطات (Click-by-Click)

لو عايز تعيد خطوة إضافة القطن والقمح بنفسك من متصفح Kaggle، اتبع الخطوات دي بالترتيب:

1. **ارفع ملف `meta.csv` القديم كداتاسيت خاصة (Private Dataset):**
   - افتح Kaggle -> اضغط **Create** فوق على الشمال -> **New Dataset**.
   - اسحب ملف `data/meta.csv` (ومعاه `models/class_names.json`) من جهازك.
   - سمّيه مثلاً `plant-doctor-existing-meta`، واتأكد إنه **Private**، واضغط **Create**.
2. **افتح نوتبوك جديدة وارفع الملف:**
   - افتح Kaggle -> **Code** -> **New Notebook**.
   - من القائمة **File** -> **Import Notebook** -> اختار ملف `notebooks/1b_add_cotton_wheat.ipynb` من جهازك.
3. **اربط الـ 3 داتاسيتس (Add Input / Add Data):**
   - من العمود اليمين اضغط **+ Add Input** ودوّر واضف:
     1. `janmejaybhoi/cotton-disease-dataset`
     2. `kushagra3204/wheat-plant-diseases`
     3. الداتاسيت الخاصة بتاعتك `plant-doctor-existing-meta` (اختار **Your Work**).
4. **ظبّط الـ GPU والإنترنت (Settings):**
   - افتح تبويب **Notebook options / Settings** على اليمين:
     - **Accelerator:** اختار **GPU T4 x2** (أو **GPU P100**).
     - **Internet:** شغّله **ON** (مهم عشان يحمّل أوزان `timm` زي `DINOv2` و`CLIP`).
5. **جرّب الأول بـ `SMOKE = True`:**
   - اتأكد إن أول خلية كود فيها `SMOKE = True` -> اضغط **Run All**.
   - راجع جدول الفئات المطبوع ومقارنة الـ `dHash` مع `meta.csv` القديمة واتأكد إنه شغال من غير أخطاء.
6. **شغّل التشغيل الكامل (`SMOKE = False`):**
   - عدّل السطر لـ `SMOKE = False` -> اضغط **Save Version** -> اختار **Save & Run All (Commit)**.
7. **نزّل المخرجات (`Output`):**
   - بعد ما يخلص، افتح النسخة واضغط تبويب **Output** ونزّل التلات ملفات دول وحطهم في `data/` محلياً:
     - `features_extra.npz`
     - `meta_extra.csv`
     - `thumbnails_extra.zip`
8. **ادمج محلياً وشغّل Notebook 2:**
   ```powershell
   .\.venv\Scripts\python.exe notebooks\merge_cotton_wheat.py
   .\.venv\Scripts\python.exe -m nbconvert --to notebook --execute --inplace --ExecutePreprocessor.kernel_name=plant-doctor notebooks\2_train_and_evaluate.ipynb
   ```

### جدول ربط فئات القطن والقمح يدوياً (`HAND_CLASS_MAP`)
| المصدر | الاسم الخام في الفولدر *(مع دمج `_test`/`_valid` للقمح)* | الاسم الموحّد | العدد الخام |
|---|---|---|---:|
| Cotton (`CC0`) | `diseased cotton leaf` | `cotton___diseased_leaf` | 356 |
| Cotton (`CC0`) | `diseased cotton plant` | `cotton___diseased_plant` | 921 |
| Cotton (`CC0`) | `fresh cotton leaf` | `cotton___healthy` | 519 |
| Cotton (`CC0`) | `fresh cotton plant` | `cotton___healthy_plant` | 514 |
| Wheat (`CC0`) | `Aphid` (+ `_test`/`_valid`) | `wheat___aphid` | 973 |
| Wheat (`CC0`) | `Black Rust` (+ `_test`/`_valid`) | `wheat___black_rust` | 646 |
| Wheat (`CC0`) | `Blast` (+ `blast_test`/`blast_test_valid`) | `wheat___blast` | 717 |
| Wheat (`CC0`) | `Brown Rust` (+ `_test`/`_valid`) | `wheat___brown_rust` | 1,341 |
| Wheat (`CC0`) | `Fusarium Head Blight` (+ `_test`/`_valid`) | `wheat___fusarium_head_blight` | 681 |
| Wheat (`CC0`) | `Healthy` (+ `_test`/`_valid`) | `wheat___healthy` | 1,070 |
| Wheat (`CC0`) | `Leaf Blight` (+ `_test`/`_valid`) | `wheat___leaf_blight` | 912 |
| Wheat (`CC0`) | `Mildew` (+ `_test`/`_valid`) | `wheat___powdery_mildew` | 1,151 |
| Wheat (`CC0`) | `Mite` (+ `_test`/`_valid`) | `wheat___mite` | 870 |
| Wheat (`CC0`) | `Septoria` (+ `_test`/`_valid`) | `wheat___septoria_leaf_blotch` | 1,214 |
| Wheat (`CC0`) | `Smut` (+ `_test`/`_valid`) | `wheat___smut` | 1,380 |
| Wheat (`CC0`) | `Stem fly` (+ `_test`/`_valid`) | `wheat___stem_fly` | 304 |
| Wheat (`CC0`) | `Tan spot` (+ `_test`/`_valid`) | `wheat___tan_spot` | 840 |
| Wheat (`CC0`) | `Yellow Rust` (+ `_test`/`_valid`) | `wheat___yellow_rust` | 1,371 |
*(كل فئة بتتقيد بحد أقصى `300` صورة بعد حذف المتشابه بالـ `dHash`، ومفيش ولا فئة أقل من 150 صورة).*

---

## ملاحظات أمانة علمية مهمة (Limitations & Guarantees)

- **المحاصيل أحادية المصدر (`single_source` — القطن والقمح):** بيانات القطن والقمح جاية كل واحدة من داتاسيت واحدة بس (`CC0`). ده معناه إن صور التدريب والاختبار متصورة بنفس الكاميرا والظروف تقريباً، فالأرقام اللي بتطلع لها قد تكون **أعلى من الأداء الحقيقي (may be inflated)** في حقول تانية، وعلشان كده بنعرضها في جدول لوحدها.
- **ضمان الـ Conformal Prediction (90%):** العتبة متعايرة على **صور برّية فقط (`wild-only calibration`)**؛ الضمان الإحصائي إن المرض الصح يكون جوه القائمة بيتحقق بس لما الصورة المرفوعة تشبه صور المعايرة الميدانية.
- **حماية المبيدات والبيئة الخارجية (`PlantDoc`):** لو دقة توصية المبيد على الاختبار الخارجي أقل من `85%`، التطبيق بيشترط إن قائمة الـ Conformal تكون فئة واحدة بس + ثقة عالية، وبيفضّل عرض زر **"اسأل مهندس زراعي"**.

---

## إزاي الذكاء الاصطناعي بيشتغل جوّه التطبيق (`app/ai.py`)

1. **تحميل الموديلات مرة واحدة عند التشغيل:** السيرفر بيقرا `models/class_names.json` و`models/model_config.json`، فلو غيّرنا الموديل أو زودنا محاصيل جديدة (زي القطن والقمح) التطبيق بيشتغل من غير أي تعديل في الكود.
2. **فحص جودة الصورة الأول:** بنشيك إن الصورة أصغر ضلع فيها `>= 64px`، وبنقيس وضوحها بالـ `Laplacian variance` (`>= 25.0`) عشان لو مهزوزة نطلب صورة أوضح بدل ما نخمن غلط.
3. **استخراج البصمات (`Flip Averaging`):** بنطلع بصمة الصورة وبصمة صورتها المعكوسة أفقياً وناخد متوسطهم بنفس إعدادات Kaggle بالضبط.
4. **بوابات الأمان بالترتيب:**
   - **بوابة المجهول (`Unknown`):** لو أعلى احتمال مرض معروف أقل من العتبة أو طلع `unknown` -> بنحذر المزارع إنها صورة غير مدعومة.
   - **حارس "سليم" (`Healthy Guard < 0.85`):** لو النتيجة `healthy` بس الثقة أقل من 85% -> مابنأكدش إنها سليمة وبنطلب مراجعة مهندس.
   - **Conformal Prediction (ببساطة):** على مجموعة معايرة برّية (`val_cal` البرّية بس)، بنحسب "درجة عدم اليقين" `score = 1 - P(المرض الصح)` لكل صورة، وبناخد عتبة تغطي 90% من الصور (`q_hat`). وقت الاستخدام، أي مرض احتماله `>= 1 - q_hat` بيدخل القائمة المضمونة (عادةً 1–3 أمراض).
   - **بوابة المبيد:** لازم الحالة `ok` وقائمة الـ Conformal فيها مرض واحد بس والثقة فوق عتبة الدقة 90%، وإلا نعرض نصائح زراعية بس + **"اسأل مهندس زراعي"**.



---

## نظام الحسابات والاستشارات والأمان (`app/db.py` + `app/main.py`)

- **الأدوار (`farmer` / `engineer` / `admin`):** التسجيل في الموقع بيسمح باختيار مزارع (`farmer`) أو مهندس زراعي (`engineer` مع الاسم وبيانات المؤهل/النقابة ورقم هاتف اختياري). حساب المهندس يبدأ بحالة `pending` (بانتظار موافقة الإدارة) ولا يمكنه فتح مسارات المهندسين قبل الاعتماد. أول حساب `admin` بيتعمل مرة واحدة من سطر الأوامر (`.\.venv\Scripts\python.exe app/db.py make-admin <username>`)، وبعدها كل الاعتمادات والرفض وإيقاف الحسابات بتتم من صفحة `/admin.html` مع تسجيلها في `audit_logs`.
- **مستشار التربة (`notebooks/3_soil_model.ipynb` + `/soil.html`):** موديل `RandomForest` (CV Macro-F1 = 99.92% على 13 محصول مناسب لمصر من داتاسيت Kaggle). ملاحظة أمانة: دقة التدريب على البيانات النظيفة ليست دقة حقلية حقيقية، ومحاصيل مصرية مهمة مثل القمح والطماطم والبطاطس غير موجودة في هذه البيانات؛ لذا النتيجة تقديرية وتحتاج تحليل تربة معملي.
- **لماذا Polling كل 5 ثوانٍ بدل WebSockets؟** الشات هنا بيطلب الرسائل الجديدة كل 5 ثوانٍ (`GET /api/consults/{id}/messages?after=<id>`) لأنه أبسط بكتير في التشغيل والصيانة على FastAPI ومناسب لطبيعة استشارة زراعية مش لعبة لحظية.
- **حماية الحسابات والصور:** كلمات المرور متشفرة بـ `Argon2id`، الجلسة بكوكي موقّع (`HttpOnly`, `SameSite=Lax`)، مع قفل 15 دقيقة بعد 5 محاولات دخول غلط، وحماية CSRF بهيدر `X-Requested-With: fetch`. الصور بتتحفظ فقط بعد موافقة المزارع، وبتتعاد كتابتها بـ Pillow لمسح بيانات الموقع (`EXIF/GPS`) ومابتظهرش إلا لصاحب الحالة أو المهندسين عبر مسار محمي.

---

## قاموس المصطلحات (Glossary)

- **Foundation Model (نموذج أساس مُدرّب مسبقاً):** شبكة رؤية عملاقة (`DINOv2`, `CLIP`) اتدرّبت على مئات الملايين من الصور؛ بنستخدمها كعيون ثابتة (`frozen`) تطلع أرقام تصف الورقة من غير ما نعيد تدريبها.
- **Flip Averaging (متوسط الصورة والمعكوسة):** بنطلع البصمة للصورة الأصلية وصورتها المعكوسة أفقياً وناخد المتوسط عشان النتيجة ماتتأثرش باتجاه الورقة.
- **dHash (البصمة الإدراكية 8×8):** خوارزمية سريعة بتحول الصورة لـ 64 بت عشان نكتشف الصور المكررة أو المتشابهة جداً (`<= 4` بت فرق) ونمنع تسربها بين التدريب والاختبار.
- **Group Split (التقسيم بالمجموعات):** كل الصور المتشابهة بتاخد نفس الـ `group_id`، وممنوع أي مجموعة تتوزع على `train` و`val` أو `test`.
- **MLP Head (طبقة التصنيف الصغيرة):** شبكة صغيرة (`512` خلية، `Dropout 0.35`, `T=0.85`) بتتدرّب **فقط على `train`** في دقايق على بصمات الـ 3072 بُعد.
- **Closed-set vs. Open-set:** الاختبار المغلق (`test_wild_closed`: 82.61%) بيستبعد صور `unknown`؛ الاختبار المفتوح (`test_wild`: 83.22%) بيشملها عشان نقيس رفض المجهول معاً.
- **Macro-F1:** متوسط الـ F1 لكل فئة بالتساوي (بيحاسب الموديل على الفئات الصغيرة مش الكبيرة بس).
- **Conformal Prediction (التوقع التوافقي):** طريقة إحصائية بتختار عتبة على مجموعة المعايرة البرّية (`val_cal` البرّية فقط، `n=1,133`) عشان المرض الصح يكون جوه القائمة المقترحة بنسبة لا تقل عن `90%` (لما الصورة تشبه صور المعايرة).
- **Single-Source Bias (تحيز المصدر الواحد):** محاصيل القطن والقمح جاية من داتاسيت واحدة بس (`CC0`)، فدقتها (`85.58%`) ممكن تكون أعلى من الواقع في حقول تانية.
- **Argon2id / CSRF / EXIF Stripping:** `Argon2id` لتشفير كلمات المرور، هيدر `X-Requested-With: fetch` لمنع طلبات المواقع التانية، وإعادة حفظ الصورة بـ `Pillow` لمسح إحداثيات الـ GPS قبل الحفظ.
- **HTTP Polling (كل 5 ثوانٍ):** المتصفح بيسأل السيرفر عن الرسايل الجديدة كل 5 ثوانٍ (`after=<id>`) لأنه أبسط وأكثر استقراراً من WebSockets لاستشارة زراعية.

لو السيرفر القديم لسه شغال، ممكن يفضل ماسك المنفذ 8000.
ساعتها المتصفح ممكن يفتح نسخة قديمة من الموقع من غير ما ناخد بالنا.
السكربت بيقفل البرنامج اللي سامع على المنفذ المختار قبل التشغيل.
وبيشغل نسخة المشروع الحالية باستخدام بايثون البيئة الافتراضية.
لو محتاج منفذ تاني شغّل `scripts/run_dev.ps1 -Port 18768`.
