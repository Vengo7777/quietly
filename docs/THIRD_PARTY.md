# Сторонние данные и компоненты

- Piper 1.9.2, Open Home Foundation: GPL-3.0. Исходный код и лицензия: https://github.com/OHF-Voice/piper1-gpl . При распространении движка необходимо соблюдать GPL; модель и интерфейс приложения не следует автоматически считать одной лицензией.
- Голос ru_RU-denis-medium: карточка https://huggingface.co/rhasspy/piper-voices/blob/f91ed70ea42ea6cd64ed84e69e1d005dade0b9d7/ru/ru_RU/denis/medium/MODEL_CARD указывает CC0 для набора данных и базового голоса. Конкретная ревизия и SHA-256 сохранены в server/models/manifest.json. Голос Ruslan с ограничением NC и Irina с неясной лицензией не используются.
- ONNX Runtime: MIT, https://github.com/microsoft/onnxruntime . Телеметрия отключается перед загрузкой голосовой сессии.
- OpenStreetMap: © OpenStreetMap contributors, ODbL 1.0; атрибуция сохранена на карте. Публичные сервисы подложки и FOSSGIS не заменяют договор и SLA промышленного размещения.
- Граница МКАД: karen07/moscow-geo, GPL-3.0; исходная лицензия хранится в data_sources/MKAD_LICENSE.txt.
- Фото Москвы: Keith Ruffles, CC BY 3.0, см. assets/images/ATTRIBUTION.md.

Этот документ фиксирует происхождение сторонних компонентов. Он не передаёт авторские права на пользовательский проект и не объявляет его публичным. Репозиторий по умолчанию создаётся закрытым.
