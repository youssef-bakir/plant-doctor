# إزاي المشروع شغال (How It Works)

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
