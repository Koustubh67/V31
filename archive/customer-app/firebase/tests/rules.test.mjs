// Security-rules tests for LocalPulse. Run with:  npm run test:rules
// Every client here is unauthenticated, because the app has no sign-in of any kind.

import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  collectionGroup,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  setLogLevel,
  updateDoc,
  deleteDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const uuid = () => randomUUID().toUpperCase();
const DAY = 24 * 60 * 60 * 1000;
const inDays = (days) => Timestamp.fromMillis(Date.now() + days * DAY);
const dateKey = (offsetDays) => new Date(Date.now() + offsetDays * DAY).toISOString().slice(0, 10);

let env;
let db;

before(async () => {
  setLogLevel('error');
  env = await initializeTestEnvironment({
    projectId: 'demo-localpulse',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (admin) => {
    const a = admin.firestore();
    await setDoc(doc(a, 'businesses/cafe'), {
      name: 'Cafe', isActive: true, modules: { menu: true, bookings: false, offers: true, loyalty: true },
    });
    await setDoc(doc(a, 'businesses/barber'), {
      name: 'Barber', isActive: true, modules: { menu: false, bookings: true, offers: false, loyalty: false },
    });
    await setDoc(doc(a, 'businesses/closed'), {
      name: 'Closed', isActive: false, modules: { menu: true, bookings: true, offers: true },
    });
    await setDoc(doc(a, 'businesses/cafe/menuItems/latte'), { name: 'Latte', price: 220, inStock: true });
    await setDoc(doc(a, 'businesses/closed/menuItems/tea'), { name: 'Tea', price: 90, inStock: true });
    await setDoc(doc(a, 'businesses/cafe/flashOffers/bogo'), {
      title: 'BOGO', remainingCount: 2, expiresAt: Timestamp.fromMillis(Date.now() + 3600_000),
    });
    await setDoc(doc(a, 'businesses/cafe/flashOffers/gone'), {
      title: 'Expired', remainingCount: 5, expiresAt: Timestamp.fromMillis(Date.now() - 60_000),
    });
    // Existing customer data that other clients must never see.
    await setDoc(doc(a, `orders/${EXISTING_ORDER}`), {
      businessId: 'cafe', customerName: 'Priya', status: 'placed', total: 220,
    });
    await setDoc(doc(a, `bookings/${EXISTING_BOOKING}`), {
      businessId: 'barber', customerName: 'Rahul', customerPhone: '+91 98765 43210', status: 'booked',
    });
    await setDoc(doc(a, `offerClaims/${EXISTING_CLAIM}`), {
      businessId: 'cafe', offerId: 'bogo', code: 'ABC234',
    });
  });
  db = env.unauthenticatedContext().firestore();
});

const EXISTING_ORDER = uuid();
const EXISTING_BOOKING = uuid();
const EXISTING_CLAIM = uuid();

function validOrder(overrides = {}) {
  return {
    businessId: 'cafe',
    items: [{ itemId: 'latte', name: 'Latte', quantity: 1, unitPrice: 220, options: [] }],
    total: 220,
    currency: 'INR',
    customerName: 'Asha',
    fulfilment: 'pickup',
    status: 'placed',
    createdAt: serverTimestamp(),
    expireAt: inDays(30),
    ...overrides,
  };
}

function bookingWrites(overrides = {}) {
  const date = dateKey(1);
  const time = '1030';
  const slotId = `barber_${date}_${time}`;
  return {
    slotId,
    slot: { businessId: 'barber', date, time, createdAt: serverTimestamp() },
    booking: {
      businessId: 'barber', slotId, date, time, serviceId: 'haircut', serviceName: 'Haircut',
      customerName: 'Asha', customerPhone: '+91 98765 43210', status: 'booked',
      createdAt: serverTimestamp(), expireAt: inDays(31),
      ...overrides,
    },
  };
}

describe('catalogue is public but read-only', () => {
  test('active businesses can be listed with the isActive filter', async () => {
    await assertSucceeds(getDocs(query(collection(db, 'businesses'), where('isActive', '==', true))));
  });

  test('listing without the isActive filter is denied', async () => {
    await assertFails(getDocs(collection(db, 'businesses')));
  });

  test('inactive businesses and their menus are hidden', async () => {
    await assertFails(getDoc(doc(db, 'businesses/closed')));
    await assertFails(getDocs(collection(db, 'businesses/closed/menuItems')));
    await assertSucceeds(getDocs(collection(db, 'businesses/cafe/menuItems')));
  });

  test('clients cannot create, edit or delete catalogue data', async () => {
    await assertFails(setDoc(doc(db, 'businesses/evil'), { name: 'Evil', isActive: true }));
    await assertFails(updateDoc(doc(db, 'businesses/cafe'), { name: 'Hacked' }));
    await assertFails(updateDoc(doc(db, 'businesses/cafe/menuItems/latte'), { price: 1 }));
    await assertFails(deleteDoc(doc(db, 'businesses/cafe/menuItems/latte')));
    await assertFails(setDoc(doc(db, 'businesses/cafe/flashOffers/new'), { title: 'Free', remainingCount: 999 }));
  });

  test('flash offers can be read via collection-group query', async () => {
    await assertSucceeds(getDocs(query(collectionGroup(db, 'flashOffers'), where('expiresAt', '>', Timestamp.now()))));
  });
});

describe('orders: write-only personal data', () => {
  test('a valid order can be placed', async () => {
    await assertSucceeds(setDoc(doc(db, `orders/${uuid()}`), validOrder()));
  });

  test('the device that placed an order can fetch it by its exact UUID', async () => {
    const id = uuid();
    await assertSucceeds(setDoc(doc(db, `orders/${id}`), validOrder()));
    await assertSucceeds(getDoc(doc(db, `orders/${id}`)));
  });

  test('NO client can list or query orders (no data leakage)', async () => {
    await assertFails(getDocs(collection(db, 'orders')));
    await assertFails(getDocs(query(collection(db, 'orders'), where('businessId', '==', 'cafe'))));
    await assertFails(getDocs(query(collectionGroup(db, 'orders'))));
  });

  test('orders cannot be changed or deleted by clients', async () => {
    await assertFails(updateDoc(doc(db, `orders/${EXISTING_ORDER}`), { status: 'completed' }));
    await assertFails(deleteDoc(doc(db, `orders/${EXISTING_ORDER}`)));
    await assertFails(setDoc(doc(db, `orders/${EXISTING_ORDER}`), validOrder()));
  });

  test('guessable / non-UUID order IDs are rejected', async () => {
    await assertFails(setDoc(doc(db, 'orders/order-1'), validOrder()));
    await assertFails(setDoc(doc(db, `orders/${randomUUID()}`), validOrder())); // lowercase
    await assertFails(getDoc(doc(db, 'orders/order-1')));
  });

  test('invalid orders are rejected', async () => {
    const bad = [
      { status: 'completed' },
      { businessId: 'closed' },
      { businessId: 'barber' }, // no menu module
      { businessId: 'nope' },
      { items: [] },
      { total: -5 },
      { customerName: '' },
      { customerName: 'x'.repeat(61) },
      { fulfilment: 'delivery' },
      { fulfilment: 'table' }, // missing table number
      { note: 'x'.repeat(301) },
      { createdAt: Timestamp.now() }, // must be server time
      { expireAt: inDays(365) }, // retention too long
      { isAdmin: true }, // unexpected field
    ];
    for (const overrides of bad) {
      await assertFails(setDoc(doc(db, `orders/${uuid()}`), validOrder(overrides)));
    }
    const { expireAt, ...withoutExpiry } = validOrder();
    await assertFails(setDoc(doc(db, `orders/${uuid()}`), withoutExpiry));
  });

  test('table orders need a table number', async () => {
    await assertSucceeds(setDoc(doc(db, `orders/${uuid()}`), validOrder({ fulfilment: 'table', tableNumber: '7' })));
  });
});

describe('bookings: atomic slot lock, private details', () => {
  test('slot lock + booking in one batch succeeds', async () => {
    const { slotId, slot, booking } = bookingWrites();
    const batch = writeBatch(db);
    batch.set(doc(db, `slots/${slotId}`), slot);
    batch.set(doc(db, `bookings/${uuid()}`), booking);
    await assertSucceeds(batch.commit());
  });

  test('the same slot cannot be booked twice', async () => {
    const first = bookingWrites();
    const batch1 = writeBatch(db);
    batch1.set(doc(db, `slots/${first.slotId}`), first.slot);
    batch1.set(doc(db, `bookings/${uuid()}`), first.booking);
    await assertSucceeds(batch1.commit());

    const second = bookingWrites({ customerName: 'Someone Else' });
    const batch2 = writeBatch(db);
    batch2.set(doc(db, `slots/${second.slotId}`), second.slot);
    batch2.set(doc(db, `bookings/${uuid()}`), second.booking);
    await assertFails(batch2.commit());
  });

  test('a booking without creating its slot lock is rejected', async () => {
    const { booking } = bookingWrites();
    await assertFails(setDoc(doc(db, `bookings/${uuid()}`), booking));
  });

  test('slot locks are public but contain no personal data', async () => {
    const { slotId, slot } = bookingWrites();
    await assertFails(setDoc(doc(db, `slots/${slotId}`), { ...slot, customerName: 'Asha' }));
    await assertSucceeds(getDocs(query(collection(db, 'slots'), where('businessId', '==', 'barber'))));
  });

  test('slot IDs must match their contents and dates must be near-term', async () => {
    const { slot } = bookingWrites();
    await assertFails(setDoc(doc(db, 'slots/barber_2099-01-01_1030'), slot));
    const farFuture = { ...slot, date: dateKey(90) };
    await assertFails(setDoc(doc(db, `slots/barber_${farFuture.date}_1030`), farFuture));
    const badTime = { ...slot, time: '2575' };
    await assertFails(setDoc(doc(db, `slots/barber_${slot.date}_2575`), badTime));
    const closed = { ...slot, businessId: 'closed' };
    await assertFails(setDoc(doc(db, `slots/closed_${slot.date}_1030`), closed));
  });

  test('NO client can list bookings or read them without the exact UUID', async () => {
    await assertFails(getDocs(collection(db, 'bookings')));
    await assertFails(getDocs(query(collection(db, 'bookings'), where('businessId', '==', 'barber'))));
    await assertFails(getDoc(doc(db, 'bookings/barber_booking')));
  });

  test('bookings cannot be altered or cancelled by clients', async () => {
    await assertFails(updateDoc(doc(db, `bookings/${EXISTING_BOOKING}`), { status: 'cancelled' }));
    await assertFails(deleteDoc(doc(db, `bookings/${EXISTING_BOOKING}`)));
  });

  test('invalid booking details are rejected', async () => {
    for (const overrides of [{ customerPhone: 'call me' }, { status: 'completed' }, { expireAt: inDays(200) }]) {
      const { slotId, slot, booking } = bookingWrites(overrides);
      const batch = writeBatch(db);
      batch.set(doc(db, `slots/${slotId}`), slot);
      batch.set(doc(db, `bookings/${uuid()}`), booking);
      await assertFails(batch.commit());
    }
  });
});

describe('flash-offer claims', () => {
  function claimBatch({ offerId = 'bogo', newCount = 1, claimId = uuid(), code = 'ABC234', claimOfferId } = {}) {
    const batch = writeBatch(db);
    batch.update(doc(db, `businesses/cafe/flashOffers/${offerId}`), { remainingCount: newCount, lastClaimId: claimId });
    batch.set(doc(db, `offerClaims/${claimId}`), {
      businessId: 'cafe', offerId: claimOfferId ?? offerId, code, createdAt: serverTimestamp(),
    });
    return batch;
  }

  test('claiming decrements the counter by one with a matching claim record', async () => {
    await assertSucceeds(claimBatch().commit());
  });

  test('cannot decrement by more than one', async () => {
    await assertFails(claimBatch({ newCount: 0 }).commit());
  });

  test('cannot reset or inflate the counter', async () => {
    await assertFails(claimBatch({ newCount: 50 }).commit());
  });

  test('counter change without a claim record is rejected', async () => {
    await assertFails(updateDoc(doc(db, 'businesses/cafe/flashOffers/bogo'), { remainingCount: 1, lastClaimId: uuid() }));
  });

  test('claim record without the counter change is rejected', async () => {
    await assertFails(setDoc(doc(db, `offerClaims/${uuid()}`), {
      businessId: 'cafe', offerId: 'bogo', code: 'ABC234', createdAt: serverTimestamp(),
    }));
  });

  test('expired offers cannot be claimed', async () => {
    await assertFails(claimBatch({ offerId: 'gone', newCount: 4 }).commit());
  });

  test('sold-out offers cannot be claimed', async () => {
    await assertSucceeds(claimBatch({ newCount: 1 }).commit());
    await assertSucceeds(claimBatch({ newCount: 0 }).commit());
    await assertFails(claimBatch({ newCount: -1 }).commit());
  });

  test('re-using an existing claim ID is rejected', async () => {
    await assertFails(claimBatch({ claimId: EXISTING_CLAIM }).commit());
  });

  test('NO client can read voucher claims, even by exact ID', async () => {
    await assertFails(getDoc(doc(db, `offerClaims/${EXISTING_CLAIM}`)));
    await assertFails(getDocs(collection(db, 'offerClaims')));
  });

  test('other fields on the offer cannot be changed', async () => {
    await assertFails(updateDoc(doc(db, 'businesses/cafe/flashOffers/bogo'), { title: 'Free everything' }));
    await assertFails(updateDoc(doc(db, 'businesses/cafe/flashOffers/bogo'), {
      expiresAt: Timestamp.fromMillis(Date.now() + 365 * DAY),
    }));
  });
});

describe('everything else is closed', () => {
  test('unknown collections are denied', async () => {
    await assertFails(getDocs(collection(db, 'users')));
    await assertFails(setDoc(doc(db, 'users/x'), { a: 1 }));
    await assertFails(setDoc(doc(db, 'loyaltyCards/x'), { stamps: 99 }));
  });
});
