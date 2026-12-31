- *Frontend:* React
- *Backend:* Node.js, Express
- *Database:* MongoDB
- *DevOps:* Docker, GitHub Actions, Amazon ECR, Amazon ECS
- *AWS authentication:* OpenID Connect (OIDC)

## Project Structure


Unit-Testing/
├── .github/workflows/   # CI/CD pipeline
├── client/              # React frontend
├── server/              # Express backend
└── README.md


## Getting Started

### Prerequisites

- Node.js and npm
- MongoDB (local or MongoDB Atlas)

### Installation

bash
git clone https://github.com/javeriayaqoob402-glitch/Unit-Testing.git
cd Unit-Testing

cd server && npm install
cd ../client && npm install


### Environment Variables

Create a .env file in server/:


PORT=5000
MONGO_URI=your_mongodb_connection_string
JWT_SECRET=your_secret_key


Never commit .env to Git.

### Run Locally

bash
# Terminal 1
cd server && npm start

# Terminal 2
cd client && npm start


## Testing

bash
npm test


## CI/CD Pipeline

1. *Test:* GitHub Actions runs the tests.
2. *Authenticate:* The deploy job assumes an AWS IAM role using OIDC, so no long-lived AWS keys are stored.
3. *Build and push:* The Docker image is pushed to Amazon ECR.
4. *Deploy:* The ECS service is updated with aws ecs update-service.

### AWS Setup Required

- An ECR repository
- An ECS cluster and service
- The GitHub OIDC provider added in IAM
- An IAM role whose trust policy allows this repository, with ECR push and ECS update permissions
- permissions: id-token: write and contents: read in the workflow

## Author
