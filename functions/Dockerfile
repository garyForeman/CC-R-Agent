# Use the official Google Cloud Functions base image for Python 3.11
# This provides a secure and optimized environment for your function.
FROM gcr.io/google-appengine/python:3.11

# Set the working directory inside the container
WORKDIR /app

# Copy the requirements file and install dependencies.
# This layer is cached by Docker, so it only re-runs if requirements.txt changes.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy the rest of your application code into the container.
COPY . .

# Set the command to run when the container starts.
# The Functions Framework will start a web server that listens for events.
# --target specifies the function name in your code (main.py).
# --signature-type tells it to expect a CloudEvent, like the one from GCS.
CMD ["functions-framework", "--target=process_ccr_pdf", "--signature-type=cloudevent"]
