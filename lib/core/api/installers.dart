import '../i18n/app_strings.dart';

/// The systems an installer can put in, as the backend names them (installers.InstallerSystem).
enum InstallerSystem {
  rooftopPv('ROOFTOP_PV'),
  plugInPv('PLUG_IN_PV'),
  battery('BATTERY'),
  solarWaterHeater('SOLAR_WATER_HEATER'),
  airHeatPump('AIR_HEAT_PUMP'),
  groundHeatPump('GROUND_HEAT_PUMP'),
  smallWind('SMALL_WIND'),
  microHydro('MICRO_HYDRO'),
  logBoiler('LOG_BOILER'),
  pelletBoiler('PELLET_BOILER'),
  biogas('BIOGAS');

  const InstallerSystem(this.code);

  /// The name the backend uses.
  final String code;

  static InstallerSystem? fromCode(String code) {
    for (final s in values) {
      if (s.code == code) return s;
    }
    return null;
  }

  String label(AppStrings t) => switch (this) {
        rooftopPv => t.sysRooftopPv,
        plugInPv => t.sysPlugInPv,
        battery => t.sysBattery,
        solarWaterHeater => t.sysSolarWaterHeater,
        airHeatPump => t.sysAirHeatPump,
        groundHeatPump => t.sysGroundHeatPump,
        smallWind => t.sysSmallWind,
        microHydro => t.sysMicroHydro,
        logBoiler => t.sysLogBoiler,
        pelletBoiler => t.sysPelletBoiler,
        biogas => t.sysBiogas,
      };
}

/// What a country's regions are called, as the backend names it (regions/countries.json "type"):
/// Romania's are counties, the US's states, Germany's Länder…
enum RegionType {
  county,
  state,
  land,
  province,
  region,
  canton,
  district,
  municipality,
  prefecture;

  static RegionType? fromCode(String? code) {
    for (final r in values) {
      if (r.name == code) return r;
    }
    return code == null ? null : region;
  }

  /// The region field's name: "Megye" for Romania, "Állam" for the US…
  String label(AppStrings t) => switch (this) {
        county => t.regionCounty,
        state => t.regionState,
        land => t.regionLand,
        province => t.regionProvince,
        region => t.regionRegion,
        canton => t.regionCanton,
        district => t.regionDistrict,
        municipality => t.regionMunicipality,
        prefecture => t.regionPrefecture,
      };
}

/// One region of a country: its ISO 3166-2 code ("RO-CJ") and its name in the interface language.
class Region {
  const Region(this.code, this.name);

  factory Region.fromJson(Map<String, dynamic> j) => Region(j['code'] as String, j['name'] as String);

  final String code;
  final String name;

  @override
  bool operator ==(Object other) => other is Region && other.code == code && other.name == name;

  @override
  int get hashCode => Object.hash(code, name);

  @override
  String toString() => '$code $name';
}

List<Region> _regions(Object? list) =>
    [for (final r in (list as List<dynamic>? ?? const [])) Region.fromJson(r as Map<String, dynamic>)];

/// One installing company, as the installers page shows it.
class Installer {
  const Installer({
    required this.id,
    required this.name,
    this.logo,
    required this.regions,
    required this.systems,
    this.website,
    this.phone,
    this.about,
  });

  factory Installer.fromJson(Map<String, dynamic> j) => Installer(
        id: j['id'] as String,
        name: j['name'] as String,
        logo: j['logo'] as String?,
        regions: _regions(j['regions']),
        systems: [
          for (final s in (j['systems'] as List<dynamic>? ?? const []))
            if (InstallerSystem.fromCode(s as String) case final x?) x,
        ],
        website: j['website'] as String?,
        phone: j['phone'] as String?,
        about: j['about'] as String?,
      );

  final String id;
  final String name;

  /// The logo's path on the backend (/api/v1/installers/logos/…), or null.
  final String? logo;

  /// The regions it works in, in the country asked for, alphabetical; empty: the whole country.
  final List<Region> regions;
  final List<InstallerSystem> systems;
  final String? website;
  final String? phone;
  final String? about;
}

/// The answer for one country: its companies, alphabetical, and all of its regions with what they are called.
class InstallerList {
  const InstallerList({required this.country, this.regionType, required this.regions, required this.companies});

  factory InstallerList.fromJson(Map<String, dynamic> j) => InstallerList(
        country: j['country'] as String,
        regionType: RegionType.fromCode(j['regionType'] as String?),
        regions: _regions(j['regions']),
        companies: [
          for (final c in (j['companies'] as List<dynamic>? ?? const [])) Installer.fromJson(c as Map<String, dynamic>),
        ],
      );

  final String country;

  /// What the country's regions are called; null when it has none.
  final RegionType? regionType;

  /// All of the country's regions, alphabetical, with or without companies.
  final List<Region> regions;
  final List<Installer> companies;
}
