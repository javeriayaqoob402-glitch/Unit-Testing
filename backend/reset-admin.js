import mongoose from 'mongoose';
import bcrypt from 'bcryptjs';

const password = process.env.ADMIN_NEW_PASSWORD;
const username = process.env.ADMIN_USER || 'admin';

if (!password || password.length < 12) {
  throw new Error('Password must be at least 12 characters.');
}

await mongoose.connect(process.env.MONGO_URL);

const hash = await bcrypt.hash(password, 12);

const result = await mongoose.connection.db
  .collection('users')
  .updateOne(
    { username },
    { $set: { passwordHash: hash } }
  );

console.log(result.matchedCount === 1
  ? 'Admin password updated successfully.'
  : 'Admin user not found.');

await mongoose.disconnect();
