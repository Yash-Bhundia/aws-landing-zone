import boto3
from botocore.exceptions import ClientError

s3 = boto3.client("s3")

SAFE = {
    "BlockPublicAcls": True,
    "IgnorePublicAcls": True,
    "BlockPublicPolicy": True,
    "RestrictPublicBuckets": True,
}


def handler(event, context):
    bucket = event["detail"]["requestParameters"]["bucketName"]

    try:
        current = s3.get_public_access_block(Bucket=bucket)["PublicAccessBlockConfiguration"]
    except ClientError as error:
        if error.response["Error"]["Code"] != "NoSuchPublicAccessBlockConfiguration":
            raise
        current = {}

    # Stops the function from triggering itself forever
    if current == SAFE:
        print(f"{bucket} is already protected")
        return

    s3.put_public_access_block(Bucket=bucket, PublicAccessBlockConfiguration=SAFE)
    print(f"FIXED: public access blocked again on {bucket}")