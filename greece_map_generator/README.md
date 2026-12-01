# Greece Procedural Map Generator (`PreHistory: Greece`)

Генератор географически достоверной 2.5D карты Древней Греции для Godot 4 (`800–400 гг. до н.э.`, ровно 15 провинций / 15 государств согласно диздоку).

## Архитектура

- `config/` — конфигурация границ (`map_bounds.json`), проекции LAEA (`projection.json`), параметров рельефа и игровых характеристик (`terrain_settings.json`), стоимости перемещения и контрольных точек (`generation_settings.json`), 15 столиц и субякорей (`provinces_15_geo.json`), а также сохраняемых ручных правок (`manual_overrides.json`).
- `processors/` — загрузка и ручной импорт открытых геоданных (`import_data.py`), перепроецирование в единую LAEA-сетку (`reproject.py`), береговая маска и мелкие острова (`coastline.py`), мозаика Copernicus DEM (`elevation.py`), батиметрия GEBCO / ETOPO 2022 и объединение высот суши и моря (`bathymetry.py`), реки и озёра (`rivers.py`), расчёт уклонов, шероховатости и плодородия (`terrain_analysis.py`).
- `historical/` — фильтрация Pleiades (`settlements.py`), античные дороги AWMC (`ancient_roads.py`), 15 канонических провинций (`regions.py`) и хронология `-800..-400` (`chronology.py`).
- `territories/` — карта стоимости перемещения (`cost_map.py`), Weighted Cost Voronoi + Multi-Source Dijkstra (`weighted_voronoi.py`), векторизация, Chaikin-сглаживание внутренних границ с сохранением береговой линии (`polygon_tools.py`), ручные правки `locked_boundary` (`boundaries.py`), проверка топологии (`validation.py`).
- `exporters/` — экспорт `heightmap.tif / .png / .raw / heightmap_f32.raw`, текстур рельефа/нормалей/глубин (`export_textures.py`), 16-битной `territory_id_map.png` и динамической палитры `territory_palette.png` (`export_id_map.py`), векторов (`export_geometry.py`) и JSON-баз для Godot (`export_database.py`).
- `validation/` — автоматическая проверка береговой линии, высот, топологии и 11 контрольных точек (Афины, Спарта, Олимп, Дельфы, Милет, Родос, Крит и др.) с отчётом `validation_report.json`.

## Запуск CLI

```powershell
# Полный цикл
greece_map_generator\.venv\Scripts\python.exe greece_map_generator\main.py --stage all

# Отдельные этапы
python main.py --stage import      # загрузка Natural Earth, Copernicus DEM, ETOPO/GEBCO, AWMC, Pleiades
python main.py --stage geography   # береговая маска + гидрография
python main.py --stage terrain     # высоты суши + батиметрия + анализ склонов и плодородия
python main.py --stage historical  # города, дороги AWMC, Pleiades, хронология
python main.py --stage territories # cost-map + Weighted Cost Dijkstra + полигоны 15 провинций
python main.py --stage export      # экспорт в Godot (assets/map/, data/map/) + validation_report.json
```

## Ручной импорт GEBCO 2026 / Copernicus GLO-30

- Чтобы использовать прямой файл **GEBCO 2026** (`.nc` или `.tif`), поместите его в `greece_map_generator/source_data/gebco/` и запустите `--stage terrain` (или `--stage all`).
- Для ультра-высокого разрешения **Copernicus DEM GLO-30 (30m)** передайте `--dem-product glo30`.
