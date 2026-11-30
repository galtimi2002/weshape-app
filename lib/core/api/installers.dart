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
        regions: [for (final r in (j['regions'] as List<dynamic>? ?? const [])) r as String],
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

  /// The regions it works in, in the country asked for; empty: the whole country.
  final List<String> regions;
  final List<InstallerSystem> systems;
  final String? website;
  final String? phone;
  final String? about;
}

/// The answer for one country: its companies, alphabetical, and the regions they name.
class InstallerList {
  const InstallerList({required this.country, required this.regions, required this.companies});

  factory InstallerList.fromJson(Map<String, dynamic> j) => InstallerList(
        country: j['country'] as String,
        regions: [for (final r in (j['regions'] as List<dynamic>? ?? const [])) r as String],
        companies: [
          for (final c in (j['companies'] as List<dynamic>? ?? const [])) Installer.fromJson(c as Map<String, dynamic>),
        ],
      );

  final String country;
  final List<String> regions;
  final List<Installer> companies;
}
