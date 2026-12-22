// Region for every function. Realtime Database triggers must run in the same region as the
// database instance: your default instance (…-default-rtdb.firebaseio.com) is in us-central1.
// If you change it, change the two "region" entries in firebase.json's hosting rewrites too.
export const REGION = 'us-central1';

// Used when a business has no valid time zone saved. Views and scans are bucketed into the
// merchant's own days ("yyyy-MM-dd"), matching how the app groups sales.
export const DEFAULT_TIME_ZONE = 'Asia/Kolkata';
