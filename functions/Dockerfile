# Use the official Google Cloud Functions base image for Python 3.11
# This provides a secure and optimized environment for your function.
FROM gcr.io/google-appengine/python:3.11

# Set the working directory inside the container
WORKDIR /app

# First, install uv itself into the container.
RUN pip install uv

# Copy dependency definitions and the lock file.
# This layer is cached by Docker, so it only re-runs if pyproject.toml changes.
COPY pyproject.toml uv.lock ./

# Use uv to install the exact dependencies from the lock file.
RUN uv pip sync --no-cache uv.lock

# Copy the rest of your application code into the container.
COPY . .

# Set the command to run when the container starts.
# The Functions Framework will start a web server that listens for events.
# --target specifies the function name in your code (main.py).
# --signature-type tells it to expect a CloudEvent, like the one from GCS.
CMD ["functions-framework", "--target=process_ccr_pdf", "--signature-type=cloudevent"]
