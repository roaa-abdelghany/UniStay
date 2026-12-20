'use strict';

// Campus positions, as in the apps' catalog.dart (universities_data.dart). The rules' campuses() list only the first four:
// the other universities are not cross-checked there.
const CAMPUSES = {
  'Cairo University, Giza': { lat: 30.0277, lng: 31.2101 },
  '6th of October University': { lat: 29.977, lng: 30.948 },
  'MSA University, October': { lat: 29.9567, lng: 30.9582 },
  'Ain Shams University': { lat: 30.077, lng: 31.285 },
  'Alexandria University': { lat: 31.2102, lng: 29.9114 },
  'Mansoura University': { lat: 31.0409, lng: 31.3485 },
  'Assiut University': { lat: 27.1809, lng: 31.1696 },
  'Zagazig University': { lat: 30.5877, lng: 31.5019 },
  'Tanta University': { lat: 30.7885, lng: 31.0003 },
  'Helwan University': { lat: 29.8625, lng: 31.3197 },
  'Benha University': { lat: 30.466, lng: 31.185 },
  'Minia University': { lat: 28.116, lng: 30.74 },
  'Beni-Suef University': { lat: 29.0786, lng: 31.085 },
  'Fayoum University': { lat: 29.3, lng: 30.84 },
  'South Valley University, Qena': { lat: 26.196, lng: 32.728 },
  'Sohag University': { lat: 26.556, lng: 31.695 },
  'Menoufia University': { lat: 30.548, lng: 31.012 },
  'Kafrelsheikh University': { lat: 31.097, lng: 30.94 },
  'Damietta University': { lat: 31.418, lng: 31.693 },
  'Port Said University': { lat: 31.256, lng: 32.284 },
  'Suez Canal University, Ismailia': { lat: 30.623, lng: 32.27 },
  'Suez University': { lat: 29.997, lng: 32.539 },
  'Damanhour University': { lat: 31.036, lng: 30.469 },
  'Aswan University': { lat: 24.082, lng: 32.899 },
  'Luxor University': { lat: 25.69, lng: 32.64 },
  'Arish University': { lat: 31.125, lng: 33.8 },
  'New Valley University, Kharga': { lat: 25.45, lng: 30.55 },
  'Matrouh University': { lat: 31.35, lng: 27.24 },
  'Sadat City University': { lat: 30.97, lng: 30.525 },
  'Al-Azhar University, Cairo': { lat: 30.064, lng: 31.315 },
  'Al-Azhar University, Assiut': { lat: 27.19, lng: 31.19 },
  'Al-Azhar University, Tanta': { lat: 30.78, lng: 31.01 },
  'Egypt University of Informatics': { lat: 30.017, lng: 31.73 },
  'Egypt-Japan University of Science and Technology': { lat: 30.876, lng: 29.604 },
  'Cairo Technological University': { lat: 30.14, lng: 31.72 },
  'Delta Technological University': { lat: 30.52, lng: 31.2 },
  'East Port Said Technological University': { lat: 31.22, lng: 32.36 },
  'Beni-Suef Technological University': { lat: 29.08, lng: 31.11 },
  'Sohag Technological University': { lat: 26.56, lng: 31.7 },
  'Arab Academy for Science, Technology and Maritime Transport, Alexandria': { lat: 31.182, lng: 29.925 },
  'Helwan National University': { lat: 29.86, lng: 31.32 },
  'Alexandria National University': { lat: 30.94, lng: 29.59 },
  'New Mansoura University': { lat: 31.415, lng: 31.6 },
  'Minya National University': { lat: 28.05, lng: 30.72 },
  'Assiut National University': { lat: 27.23, lng: 31.26 },
  'Zagazig National University': { lat: 30.58, lng: 31.5 },
  'Benha National University': { lat: 30.38, lng: 31.19 },
  'Tanta National University': { lat: 30.78, lng: 31.0 },
  'Fayoum National University': { lat: 29.3, lng: 30.85 },
  'Menoufia National University': { lat: 30.96, lng: 30.53 },
  'Suez Canal National University': { lat: 30.6, lng: 32.3 },
  'Beni-Suef National University': { lat: 29.08, lng: 31.09 },
  'South Valley National University': { lat: 26.2, lng: 32.73 },
  'Kafrelsheikh National University': { lat: 31.1, lng: 30.95 },
  'Damanhour National University': { lat: 31.04, lng: 30.47 },
  'Cairo National University': { lat: 30.03, lng: 31.21 },
  'Ain Shams National University': { lat: 30.08, lng: 31.29 },
  'Galala University': { lat: 29.523, lng: 32.347 },
  'King Salman International University': { lat: 28.24, lng: 33.62 },
  'Alamein International University': { lat: 30.825, lng: 28.95 },
  'German University in Cairo (GUC)': { lat: 29.987, lng: 31.439 },
  'American University in Cairo (AUC)': { lat: 30.019, lng: 31.5 },
  'British University in Egypt (BUE)': { lat: 30.119, lng: 31.607 },
  'Future University in Egypt (FUE)': { lat: 30.0215, lng: 31.475 },
  'German International University (GIU)': { lat: 30.02, lng: 31.74 },
  'Misr International University (MIU)': { lat: 30.147, lng: 31.49 },
  'Misr University for Science and Technology (MUST)': { lat: 29.945, lng: 30.91 },
  'Nile University': { lat: 30.02, lng: 30.977 },
  'Ahram Canadian University': { lat: 29.981, lng: 30.94 },
  'Modern University for Technology and Information (MTI)': { lat: 30.005, lng: 31.305 },
  'Egyptian Russian University': { lat: 30.15, lng: 31.75 },
  'Heliopolis University': { lat: 30.12, lng: 31.63 },
  'Badr University in Cairo (BUC)': { lat: 30.138, lng: 31.723 },
  'Delta University for Science and Technology': { lat: 31.44, lng: 31.52 },
  'Sinai University': { lat: 31.12, lng: 33.81 },
  'Pharos University in Alexandria': { lat: 31.238, lng: 29.98 },
  'Canadian International College (CIC)': { lat: 30.03, lng: 31.49 },
  'Egyptian Chinese University': { lat: 30.05, lng: 31.43 },
  'Deraya University': { lat: 28.03, lng: 30.77 },
  'Sphinx University': { lat: 27.25, lng: 31.27 },
  'New Giza University (NGU)': { lat: 29.99, lng: 30.95 },
  'Zewail City of Science and Technology': { lat: 30.017, lng: 30.976 },
  'Nahda University, Beni Suef': { lat: 29.06, lng: 31.11 },
  'Horus University, Damietta': { lat: 31.43, lng: 31.67 },
  'Al Ryada University for Science and Technology': { lat: 30.97, lng: 30.53 },
  'French University in Egypt': { lat: 30.01, lng: 31.74 },
  'Egyptian E-Learning University (EELU)': { lat: 30.01, lng: 31.2 },
  'Arab Open University, Egypt': { lat: 30.044, lng: 31.455 },
  'Salam University': { lat: 30.066, lng: 31.347 },
  'Higher Technological Institute, 10th of Ramadan': { lat: 30.291, lng: 31.739 },
  'Sadat Academy for Management Sciences': { lat: 29.97, lng: 31.28 },
  'Higher Institute of Engineering, Shorouk Academy': { lat: 30.119, lng: 31.61 },
  'Higher Institute of Computers and Information Technology, Shorouk': { lat: 30.12, lng: 31.605 },
  'Higher Institute of Tourism and Hotels, Alexandria': { lat: 31.19, lng: 29.9 },
  'Higher Institute of Cinema': { lat: 30.013, lng: 31.15 },
  'Higher Institute of Theatrical Arts': { lat: 30.013, lng: 31.15 },
  'Higher Institute of Applied Arts, 6th of October': { lat: 29.95, lng: 30.92 },
  'Higher Institute of Social Work, Cairo': { lat: 30.06, lng: 31.24 },
  'Higher Institute of Engineering and Technology, New Cairo': { lat: 30.03, lng: 31.47 },
  'Higher Institute of Management Sciences, Maadi': { lat: 29.96, lng: 31.26 },
  'Higher Institute of Specific Studies': { lat: 30.05, lng: 31.25 },
  'Higher Institute of Languages, Cairo': { lat: 30.06, lng: 31.26 },
  'Higher Institute for Computers and Management, Mansoura': { lat: 31.04, lng: 31.37 },
  'Higher Institute of Tourism and Hotels, Cairo': { lat: 30.09, lng: 31.33 },
  'Higher Institute of Physical Education, Cairo': { lat: 30.03, lng: 31.21 },
  'Higher Institute of Cooperative and Administrative Studies': { lat: 30.07, lng: 31.28 },
  'Egyptian Institute of Journalism': { lat: 30.05, lng: 31.24 },
  'Technical Health Institute, Cairo': { lat: 30.06, lng: 31.23 },
  'Technical Nursing Institute, Cairo': { lat: 30.05, lng: 31.24 },
  'Industrial Technical Institute, Helwan': { lat: 29.85, lng: 31.33 },
  'Maritime Technical Institute, Alexandria': { lat: 31.19, lng: 29.89 },
};

/** Great-circle distance in km, as the app computes it (geo.dart), rounded to 0.1 km. */
function distanceFor(university, lat, lng) {
  // Own keys only: "toString" or "constructor" are not campuses.
  if (!Object.hasOwn(CAMPUSES, university)) return null;
  const campus = CAMPUSES[university];
  if (typeof lat !== 'number' || typeof lng !== 'number') return null;
  const rad = (deg) => (deg * Math.PI) / 180;
  const a =
    Math.sin(rad(lat - campus.lat) / 2) ** 2 +
    Math.cos(rad(campus.lat)) * Math.cos(rad(lat)) * Math.sin(rad(lng - campus.lng) / 2) ** 2;
  const km = 2 * 6371 * Math.asin(Math.min(1, Math.sqrt(a)));
  return Math.round(km * 10) / 10;
}

// The walking time shown with a distance is an estimate, as in the apps' geo.dart: change both
// together. It assumes a walk at 4.8 km/h along streets that make the way 1.3 times the straight
// line the distances are measured on.
const WALKING_KM_PER_HOUR = 4.8;
const WALKING_DETOUR_FACTOR = 1.3;

/** About how many minutes it takes to walk to a place `km` away in a straight line; at least 1. */
function walkingMinutes(km) {
  return Math.max(1, Math.round(((km * WALKING_DETOUR_FACTOR) / WALKING_KM_PER_HOUR) * 60));
}

module.exports = { CAMPUSES, distanceFor, walkingMinutes };
