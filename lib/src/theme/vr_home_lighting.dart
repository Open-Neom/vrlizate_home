/// Lighting is independent of the UI palette. Automatic follows the local
/// civil clock of the device hosting the Home, without location permissions.
enum VrHomeLighting {
  automatic('Hora del visor'),
  dawn('Amanecer'),
  day('Día'),
  dusk('Atardecer'),
  night('Noche');

  const VrHomeLighting(this.label);
  final String label;

  VrHomeLighting at(DateTime localTime) {
    if (this != automatic) return this;
    final hour = localTime.toLocal().hour;
    if (hour < 6 || hour >= 20) return night;
    if (hour < 8) return dawn;
    if (hour < 18) return day;
    return dusk;
  }
}
